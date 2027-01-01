#!/bin/bash
# Validador do grafana.yml.
# Verifica via SSH se o serviço está ativo e se o provisioning (datasource e
# dashboard) foi carregado sem erros, e a partir desta máquina se a interface
# responde pela rede.
# Deve ser executado da raiz do projeto.

# ==========================================
# Variaveis
# ==========================================

MONITOR_INVENTORY="observability/inventory.yml"
MONITOR=$(grep 'ansible_host:' "$MONITOR_INVENTORY" | awk '{print $2}' | head -1)
MONITOR_USER=$(grep 'ansible_user:' "$MONITOR_INVENTORY" | awk '{print $2}' | head -1)
KEY="$HOME/.ssh/id_ed25519"
PORT=3000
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
# Validar Grafana
# ==========================================

echo ""
echo "========================================"
echo "  Validacao Grafana"
echo "========================================"

echo ""
echo "--- Monitor: $MONITOR ---"

SERVICE=$(ssh_run $MONITOR "systemctl is-active grafana-server")
check "Servico grafana-server ativo" "$SERVICE" "active"

ENABLED=$(ssh_run $MONITOR "systemctl is-enabled grafana-server")
check "Servico habilitado no boot" "$ENABLED" "enabled"

HOLD=$(ssh_run $MONITOR "apt-mark showhold")
check "Pacote grafana em hold" "$HOLD" "grafana"

HEALTH=$(curl -s --max-time 5 "http://$MONITOR:$PORT/api/health")
check "Interface acessivel pela rede" "$HEALTH" '"database": *"ok"'

# ==========================================
# Validar provisioning
# ==========================================

echo ""
echo "--- Provisioning ---"

DATASOURCE=$(ssh_run $MONITOR "sudo grep -c 'url: http://localhost:9090' /etc/grafana/provisioning/datasources/prometheus.yml")
check "Datasource Prometheus provisionado" "$DATASOURCE" "^1$"

DASHBOARD=$(ssh_run $MONITOR "test -s /var/lib/grafana/dashboards/node-exporter-full.json && echo presente")
check "Dashboard Node Exporter Full presente" "$DASHBOARD" "presente"

RULES=$(ssh_run $MONITOR "sudo grep -c '^ *- uid: pi-' /etc/grafana/provisioning/alerting/rules.yml")
check "Regras de alerta provisionadas (13)" "$RULES" "^13$"

CONTACT=$(ssh_run $MONITOR "sudo grep -c 'type: telegram' /etc/grafana/provisioning/alerting/contact-points.yml")
check "Contact point Telegram provisionado" "$CONTACT" "^1$"

ERRORS=$(ssh_run $MONITOR "sudo journalctl -u grafana-server -b --no-pager | grep -ci 'level=error.*provisioning'")
check "Sem erros de provisioning no log" "$ERRORS" "^0$"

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
echo "  Acesse: http://$MONITOR:$PORT"
echo ""

[ $FAIL -eq 0 ] && exit 0 || exit 1
