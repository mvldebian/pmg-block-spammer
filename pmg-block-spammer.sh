#!/bin/bash

# ======================================================================================================
# Script: pmg-block-spammer.sh
# Por Marcelo Leães - marcelo@spamcop.com.br
# Descrição: Bloqueia remetentes que enviarem mais de 100 e-mails em 1 hora ou outro valor configurado.
# mas verifica antes se estão na whitelist (grupo Who específico).
# Envia alerta por e-mail com lista dos bloqueados.
# Dependências: pmgsh, jq, mail (ou sendmail)
#
# Para criar as Whos necessárias, execute:
# pmgsh create /config/ruledb/who --name PMG-Blacklist
# pmgsh create /config/ruledb/who --name PMG-Whitelist
#
# Para obter os ID's das Whos, necessários para o script execute:
# pmgsh get /config/ruledb/who
#
# Para criar a regra de MailFilter automaticamente execute:
# pmgsh create /config/ruledb/rules --name "PMG-Block-Spammers" --priority 99 --direction 1 --active 1
#
# Agendamento do script no contrab, rodando à cada 10 minutos
# */10 * * * *    /caminho/para/pmg-block-spammer.sh >> /var/log/pmg-block-spammer.log 2>&1
# ======================================================================================================

LIMITE=25
INTERVALO_MINUTOS=60
BLACKLIST_GROUP_ID=37
WHITELIST_GROUP_ID=38
ALERT_EMAIL="marcelo@spamcop.com.br"
ALERT_SUBJECT="[PMG] Novos Remetentes Bloqueados"
ALERT_MESSAGE="Olá,

O PMG identificou remetentes que enviaram mais de $LIMITE e-mails nos últimos $INTERVALO_MINUTOS minutos e os bloqueou automaticamente.

Segue a lista dos endereços recém-bloqueados:

"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

is_in_whitelist() {
    local email="$1"
    local found
    found=$(pmgsh get "/config/ruledb/who/$WHITELIST_GROUP_ID/objects" 2>/dev/null | jq -r --arg email "$email" '.[] | select(.email == $email) | .email')
    [ -n "$found" ]
}

send_alert() {
    local recipient="$1"
    local subject="$2"
    local body="$3"

    if command -v mail &>/dev/null; then
        echo "$body" | mail -s "$subject" "$recipient"
    elif command -v sendmail &>/dev/null; then
        (echo "Subject: $subject"; echo; echo "$body") | sendmail -t "$recipient"
    else
        log "AVISO: Nenhum comando de e-mail (mail/sendmail) encontrado."
        return 1
    fi
    if [ $? -eq 0 ]; then
        log "Alerta enviado para $recipient"
    else
        log "Falha ao enviar alerta para $recipient"
    fi
}

if ! command -v pmgsh &>/dev/null; then
    log "ERRO: pmgsh não encontrado. Certifique-se de que os serviços estejam rodando."
    exit 1
fi

if ! command -v jq &>/dev/null; then
    log "ERRO: Pacote jq não encontrado. Instale com 'apt-get install jq'."
    exit 1
fi

if ! pmgsh get "/config/ruledb/who/$WHITELIST_GROUP_ID" &>/dev/null; then
    log "AVISO: Grupo de whitelist com ID $WHITELIST_GROUP_ID não encontrado. Todos os remetentes serão bloqueados."
    # Define WHITELIST_GROUP_ID como vazio para pular a verificação
    WHITELIST_GROUP_ID=""
fi

ENDTIME=$(date +%s)
STARTTIME=$((ENDTIME - INTERVALO_MINUTOS * 60))

log "Consultando remetentes com mais de $LIMITE e-mails nos últimos $INTERVALO_MINUTOS minutos..."

STATS=$(pmgsh get /statistics/sender --starttime "$STARTTIME" --endtime "$ENDTIME" 2>/dev/null)

if [ -z "$STATS" ] || [ "$STATS" = "null" ]; then
    log "Tentando endpoint /statistics/senders..."
    STATS=$(pmgsh get /statistics/senders --starttime "$STARTTIME" --endtime "$ENDTIME" 2>/dev/null)
fi

if [ -z "$STATS" ] || [ "$STATS" = "null" ]; then
    log "ERRO: Falha ao obter estatísticas. Verifique se o pmgsh está sendo executado."
    log "Dica: Execute 'pmgsh login' como root para obter um ticket."
    exit 1
fi

SPAMMERS=$(echo "$STATS" | jq -r --argjson limite "$LIMITE" '.[] | select(.count > $limite) | .sender')

if [ -z "$SPAMMERS" ]; then
    log "Nenhum remetente excedeu o limite de $LIMITE e-mails."
    exit 0
fi

log "Remetentes infratores encontrados:"
echo "$SPAMMERS"

BLOCKED_LIST=()
for SENDER in $SPAMMERS; do

    if [ -n "$WHITELIST_GROUP_ID" ] && is_in_whitelist "$SENDER"; then
        log "O e-mail $SENDER está na whitelist. Ignorando."
        continue
    fi

    EXISTE=$(pmgsh get "/config/ruledb/who/$BLACKLIST_GROUP_ID/objects" 2>/dev/null | jq -r --arg email "$SENDER" '.[] | select(.email == $email) | .email')
    if [ -n "$EXISTE" ]; then
        log "O e-mail $SENDER já está bloqueado. Pulando."
        continue
    fi

    log "Adicionando $SENDER à blacklist (grupo ID $BLACKLIST_GROUP_ID)..."
    pmgsh create "/config/ruledb/who/$BLACKLIST_GROUP_ID/email" --email "$SENDER"
    if [ $? -eq 0 ]; then
        log "SUCESSO: $SENDER bloqueado."
        BLOCKED_LIST+=("$SENDER")
    else
        log "ERRO: Falha ao bloquear $SENDER."
    fi
done

if [ ${#BLOCKED_LIST[@]} -gt 0 ]; then
    BODY="$ALERT_MESSAGE"
    for email in "${BLOCKED_LIST[@]}"; do
        BODY+="- $email \n"
    done

    if [ -n "$ALERT_EMAIL" ]; then
        send_alert "$ALERT_EMAIL" "$ALERT_SUBJECT" "$BODY"
    else
        log "ALERT_EMAIL não foi configurado. Pulando envio."
    fi
else
    log "Nenhum novo bloqueio foi realizado. Alerta não enviado."
fi

log "Processo concluído."
