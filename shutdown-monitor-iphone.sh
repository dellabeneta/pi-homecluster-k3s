#!/bin/sh

MONITOR="192.168.18.246"
USER="della"

echo "Iniciando desligamento gracefully..."

# 1. Encerra o Grafana (primeiro, para não enviar alertas durante o desligamento)
echo "Parando Grafana em $MONITOR..."
ssh "$USER@$MONITOR" "sudo systemctl stop grafana-server && sync"

# 2. Encerra o Prometheus (grava o banco de métricas no SD de forma limpa)
echo "Parando Prometheus em $MONITOR..."
ssh "$USER@$MONITOR" "sudo systemctl stop prometheus && sync"

# 3. Encerra o túnel da Cloudflare
echo "Parando cloudflared em $MONITOR..."
ssh "$USER@$MONITOR" "sudo systemctl stop cloudflared && sync"

# 4. Desliga a PI
echo "Desligando $MONITOR..."
ssh "$USER@$MONITOR" "sudo shutdown -h now"
