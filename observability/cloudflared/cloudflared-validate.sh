#!/bin/bash
# Validador do cloudflared.yml.
# Verifica via SSH se o serviço está ativo na placa monitor e se o túnel
# está conectado à Cloudflare.
# Deve ser executado da raiz do projeto.

# ==========================================
# Variaveis
# ==========================================

MONITOR_INVENTORY="observability/inventory.yml"
MONITOR=$(grep 'ansible_host:' "$MONITOR_INVENTORY" | awk '{print $2}' | head -1)
MONITOR_USER=$(grep 'ansible_user:' "$MONITOR_INVENTORY" | awk '{print $2}' | head -1)
KEY="$HOME/.ssh/id_ed25519"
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
# Validar cloudflared
# ==========================================

echo ""
echo "========================================"
echo "  Validacao cloudflared"
echo "========================================"

echo ""
echo "--- Monitor: $MONITOR ---"

SERVICE=$(ssh_run $MONITOR "systemctl is-active cloudflared")
check "Servico cloudflared ativo" "$SERVICE" "^active"

ENABLED=$(ssh_run $MONITOR "systemctl is-enabled cloudflared")
check "Servico habilitado no boot" "$ENABLED" "^enabled"

HOLD=$(ssh_run $MONITOR "apt-mark showhold")
check "Pacote cloudflared em hold" "$HOLD" "cloudflared"

READY=$(ssh_run $MONITOR "curl -s --max-time 5 http://127.0.0.1:20241/ready")
check "Tunel conectado a Cloudflare" "$READY" '"readyConnections":[1-9]'

TOKEN=$(ssh_run $MONITOR "sudo stat -c '%a %U' /etc/cloudflared/token.env")
check "Token legivel apenas pelo root" "$TOKEN" "^600 root"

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
