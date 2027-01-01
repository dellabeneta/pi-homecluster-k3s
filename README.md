![Banner](banner/banner.png)

# Pi Homecluster K3s

Bem-vindo ao projeto Pi Homecluster K3s. Este repositório contém toda a automação necessária para provisionar e configurar um cluster Kubernetes (K3s) em placas Raspberry Pi, desde a gravação do sistema operacional no cartão SD até a inicialização completa do cluster.

A automação foi inteiramente projetada para transformar placas "limpas" em um cluster de laboratório pronto para receber suas aplicações.

Veja o provisionamento em ação no [Asciinema](https://asciinema.org/a/oWqD12rdszhDPKR6).

## Pré-requisitos

| Ferramenta | Descrição |
| :--- | :--- |
| Sistema Operacional | Linux (testado em distribuições baseadas em Debian/Ubuntu) |
| Dependências Flashcard | `curl`, `xz`, `dd` instalados para gravar o sistema no SD |
| Ansible | Instalado na máquina host para executar os playbooks de configuração |
| Raspberry Pis | Placas Raspberry Pi com seus respectivos cartões SD e fonte de alimentação |

## Fluxo de Uso

O provisionamento do cluster é dividido em etapas sequenciais e lógicas. Abaixo está a ordem exata em que você deve executar os comandos e playbooks.

### 1. Gravação do Cartão SD

O primeiro passo é gravar a imagem do Debian no cartão SD e preencher configurações importantes, como IP, Gateway, DNS e Chave SSH. Insira o cartão SD no seu computador, garanta a permissão de execução e execute:

```bash
chmod +x flashcard.sh
./flashcard.sh
```

> [!IMPORTANT]
> **Execute o script SEM sudo.** O script solicitará a senha de administrador (`sudo`) internamente apenas para as etapas que realmente exigem privilégios (como `dd` e `mount`). Isso garante que suas variáveis de ambiente (como o caminho da sua Chave SSH) sejam lidas corretamente.

Siga os prompts interativos do script. Quando finalizado, insira o cartão na Raspberry Pi, conecte o cabo de rede e ligue a placa. 

Você também pode verificar o que seria configurado sem gravar nada usando o modo de simulação:

```bash
./flashcard.sh --dry-run
```

### 2. Configuração do Inventário

Edite o arquivo `inventory.yml` na raiz do projeto para refletir a topologia da sua rede.

| Node | Tipo | IP de Exemplo |
| :--- | :--- | :--- |
| `controlplane` | Control Plane | 192.168.18.240 |
| `worker01` | Worker Node | 192.168.18.242 |
| `worker02` | Worker Node | 192.168.18.244 |

Atualize os IPs na propriedade `ansible_host` de acordo com os IPs que você definiu usando o `flashcard.sh`.

### 3. Execução dos Playbooks

A partir deste momento toda a configuração é feita via Ansible. Acesse o diretório onde você clonou o projeto e execute os playbooks listados abaixo na ordem exata.

| Ordem | Playbook | Comando | Objetivo |
| :--- | :--- | :--- | :--- |
| **Passo 1** | `bootstrap.yml` | `ansible-playbook -i inventory.yml playbooks/bootstrap.yml` | Instala dependências básicas como Python3 via SSH diretamente usando o usuário root. |
| **Passo 2** | `nodes.yml` | `ansible-playbook -i inventory.yml playbooks/nodes.yml` | Instala utilitários, configura o hostname, gerencia cgroups, desabilita a swap e o WiFi, e cria o usuário `k3s`. Por questões de segurança, bloqueia permanentemente acessos via usuário root na rede. |
| **Passo 3** | `k3s.yml` | `ansible-playbook -i inventory.yml playbooks/k3s.yml` | Instala o K3s Server no plano de controle, e em seguida instala e associa os agentes (Workers). Finaliza validando a integridade da comunicação. |

**Dica de Validação:** O diretório `playbooks` possui scripts como `bootstrap-validate.sh`, `nodes-validate.sh` e `k3s-validate.sh` que podem ser executados após cada etapa para testar e garantir individualmente que o provisionamento ocorreu com sucesso em todos os nós.

### 4. Observabilidade (opcional)

Métricas dos nodes, dashboards e alertas no Telegram. Prometheus e Grafana rodam numa placa separada, a `monitor`, fora do cluster, para continuar funcionando mesmo com ele desligado. Este passo é independente e pode ser executado a qualquer momento após o cluster estar operacional.

| Componente | Onde roda | Papel |
| :--- | :--- | :--- |
| node_exporter | Todos os nodes e a placa monitor | Coleta CPU, RAM, disco, rede, temperatura e estado dos serviços |
| Prometheus | Placa monitor | Busca e armazena as métricas |
| Grafana | Placa monitor | Dashboards e alertas no Telegram |
| cloudflared | Placa monitor | Acesso externo ao Grafana |

Consulte o guia completo em [observability/README.md](observability/README.md).

### 5. Desligamento

Para desligar com segurança, os scripts param os serviços antes de desligar as placas. No cluster, a ordem é: agentes dos workers, server do control plane e, só então, as placas. Na `monitor`: Grafana, Prometheus, túnel da Cloudflare e, por fim, a placa.

| Script | Desliga | Onde usar | Comando |
| :--- | :--- | :--- | :--- |
| `shutdown-k3s.sh` | Cluster | Linux (bash) | `./shutdown-k3s.sh` |
| `shutdown-k3s-iphone.sh` | Cluster | iSH no iPhone | `sh shutdown-k3s-iphone.sh` |
| `shutdown-monitor.sh` | Placa monitor | Linux (bash) | `./shutdown-monitor.sh` |
| `shutdown-monitor-iphone.sh` | Placa monitor | iSH no iPhone | `sh shutdown-monitor-iphone.sh` |

> [!TIP]
> Para desligar tudo, comece pela `monitor` e depois desligue o cluster. Assim os alertas de "Node down" não são enviados.

> [!NOTE]
> Se só o cluster for desligado, a placa `monitor` continua ligada, envia ao Telegram o alerta "Node down" de cada node e o repete a cada 1h até o cluster voltar.

## Conclusão

Após a execução do último playbook, seu cluster estará pronto e operacional. Basta copiar o arquivo de conexão do control plane para a sua máquina ou utilizar a ferramenta `kubectl` diretamente a partir do nó principal para começar a orquestrar seus containers!

<br>
