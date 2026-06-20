Script para controle de Spammers

Script padronizável e automatizado para o gerenciamento de fluxo de e-mails, projetado para mitigar abusos através das seguintes etapas:

1 - Limite de Envio (Rate Limiting): Define um teto máximo de mensagens permitidas dentro de um período pré-determinado.

2 - Análise de Excedentes: Caso o limite seja ultrapassado, o remetente é preventivamente direcionado para uma lista de bloqueio.

3 - Filtro de Exceções (Allowlist): Antes de confirmar o bloqueio, o sistema consulta uma lista de liberações.

Esta lista autoriza automaticamente remetentes confiáveis de alto volume (como emissores de notas fiscais eletrônicas e sistemas integrados via SMTP)
evitando falsos positivos e interrupções em serviços críticos.
