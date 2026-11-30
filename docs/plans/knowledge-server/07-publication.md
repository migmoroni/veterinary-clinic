# Fase 07 — Publicação E Distribuição Pelo Rails

Dependência: [fase 06](06-incremental-format.md) aprovada.

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Publicar releases prontas e disponibilizá-las aos apps por idioma e compatibilidade.
Build e publicação são operações distintas; a promoção não refaz DuckDB.
Downloads e descoberta de versão não iniciam jobs de geração.

## 2. Contrato/Schema

Fechar `POST /admin/publications`, descoberta do manifest e downloads. O manifest
declara sequência/canal, release, schema, idiomas, snapshots, deltas, objetos,
tamanhos, checksums e capacidades exigidas do consumidor. Definir respostas para
idioma ou schema incompatíveis, ausência de atualização e base sem delta.

Assinar o manifest com criptografia assimétrica e bytes canônicos definidos;
cliente recebe somente a chave pública. Escolher algoritmo e bibliotecas mantidas
antes de implementar. A credencial administrativa e a chave de assinatura têm
funções distintas. Não usar um segredo HMAC compartilhado com todos os clientes
como assinatura pública. Confiança de desenvolvimento e produção são separadas.

Objetos são imutáveis. Conferir sua disponibilidade antes de promover o canal
atomicamente. A retenção preserva o snapshot atual, a base de delta suportada e
os objetos ainda referenciados. Banco operacional e filesystem têm uma ordem de
finalização que permite recuperação de falhas, sem transação fictícia entre ambos.

## 3. Teste

Publicar e repetir a operação sem sobrescrever bytes. Interromper cada passo antes
da promoção e comprovar que o canal anterior funciona. Cobrir release incompleta,
assinatura inválida, incompatibilidade, duas promoções concorrentes, acesso
administrativo indevido e downloads por caminho arbitrário. Validar transferência
em blocos, Range/retomada, ETag e correspondência dos bytes com o manifest.

## 4. Implementação Mínima

Usar controllers, transações/locks Active Record, serviços Rails e entrega de
arquivos pelo stack HTTP do servidor. Publicar apenas identidades registradas;
não expor diretórios de fonte/staging. Manter o armazenamento local configurado
como destino inicial; não adicionar abstração de múltiplos providers.

## 5. Quality Gate

```sh
bin/rails test test/integration/publications_test.rb test/integration/artifact_downloads_test.rb
```

Exigir bytes servidos por HTTP, verificação de assinatura e preservação do canal
sob falha. Completar os gates comuns e a skill. Próxima fase: 08.
