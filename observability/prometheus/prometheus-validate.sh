#!/bin/bash
# Validador do prometheus.yml.
# Verifica via SSH se o serviço está ativo na placa monitor e, a partir desta
# máquina, se a API responde e se cada node_exporter está sendo coletado (up).
# Deve ser executado da raiz do projeto.

# ==========================================
# Variaveis
# ==========================================

MONITOR_INVENTORY="observability/inventory.yml"
MONITOR=$(grep 'ansible_host:' "$MONITOR_INVENTORY" | awk '{print $2}' | head -1)
MONITOR_USER=$(grep 'ansible_user:' "$MONITOR_INVENTORY" | awk '{print $2}' | head -1)
HOSTNAMES=$(grep -h 'hostname:' inventory.yml "$MONITOR_INVENTORY" | awk '{print $2}')
KEY="$HOME/.ssh/id_ed25519"
PORT=9090
API="http://$MONITOR:$PORT/api/v1"
PASS=0
FAIL=0

# ==========================================
# Funcoes
# ==========================================

ssh_run() {
    ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no \
        -i $KEY $MONITOR_USER@$1 "$2" 2>/dev/null
}

check() {
    DESC=$1
    RESULT=$2
    EXPECTED=$3

    if echo "$RESULT" | grep -q "$EXPECTED"; then
        echo "  ✅ $DESC"
        PASS=$((PASS + 1))
    else
        echo "  ❌ $DESC"
        echo "     Esperado: $EXPECTED"
        echo "     Obtido:   $RESULT"
        FAIL=$((FAIL + 1))
    fi
}

# ==========================================
# Validar Prometheus
# ==========================================

echo ""
echo "========================================"
echo "  Validacao Prometheus"
echo "========================================"

echo ""
echo "--- Monitor: $MONITOR ---"

SERVICE=$(ssh_run $MONITOR "systemctl is-active prometheus")
check "Servico prometheus ativo" "$SERVICE" "active"

ENABLED=$(ssh_run $MONITOR "systemctl is-enabled prometheus")
check "Servico habilitado no boot" "$ENABLED" "enabled"

CONFIG=$(ssh_run $MONITOR "sudo promtool check config /etc/prometheus/prometheus.yml 2>&1")
check "Configuracao valida (promtool)" "$CONFIG" "SUCCESS"

READY=$(curl -s --max-time 5 "http://$MONITOR:$PORT/-/ready")
check "API acessivel pela rede" "$READY" "Ready"

# ==========================================
# Validar targets
# ==========================================

echo ""
echo "--- Targets (job node) ---"

for NAME in $HOSTNAMES; do
    UP=$(curl -s --max-time 5 -G "$API/query" --data-urlencode "query=up{job=\"node\",instance=\"$NAME\"}")
    check "node_exporter $NAME coletado (up=1)" "$UP" '"value":\[[0-9.]*,"1"\]'
done

# ==========================================
# Consulta real
# ==========================================

echo ""
echo "--- Temperatura atual (PromQL) ---"
curl -s --max-time 5 -G "$API/query" --data-urlencode 'query=node_thermal_zone_temp' \
    | grep -o '"instance":"[^"]*"\|"value":\[[0-9.]*,"[0-9.]*"\]' \
    | paste - - | sed -E 's/"instance":"([^"]*)".*,"([0-9.]*)"\]/  \1: \2 °C/'

# ==========================================
# Resultado
# ==========================================

echo ""
echo "========================================"
echo "  Resultado Final"
echo "========================================"
echo "  ✅ Passou: $PASS"
echo "  ❌ Falhou: $FAIL"
echo "========================================"
echo ""

[ $FAIL -eq 0 ] && exit 0 || exit 1
