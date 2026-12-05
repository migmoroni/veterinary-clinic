# H06 — Atualização Incremental No App

Estado: pendente. Dependência: [H05](05-app-consumption.md) aprovada.
Ler [state](state.md) e [contratos](contracts.md).

## 1. Especificação

Completar descoberta → seleção → download → verificação → aplicação em staging
→ ativação → limpeza. O produtor gera A/B/C; Rails recebe e publica os artefatos.
O app instalado sem conteúdo obtém A, registra fatos privados e recebe B/C sem
nova build do executável.

## 2. Contrato/Schema

Persistir o estado de instalação e a recuperação de cada transição. Reservar
espaço para base, delta, staging e objetos novos. Ativar SQLite e mídias como
conjunto, fechando/reabrindo conexões e invalidando caches. Retenção considera
os locales instalados e objetos compartilhados.

Verificar origem/redirects, limites, assinatura, sequência contra replay e prova
do codec escolhido. Snapshot cobre os casos do
[contrato de artefatos](../../../../veterinary-clinic-data/docs/knowledge-artifact-contract.md).
Retiradas mantêm referências e fatos privados; ausência de destino é um estado
explícito do resolvedor, não uma mudança de identidade.

## 3. Teste

Provar A → B → C, repetição idempotente, troca de idioma, base fora da janela e
mudança de schema. Contar requests/bytes: no caso incremental, B completo não é
baixado; mídia verificada não é transferida outra vez.

Injetar queda, corrupção, disco insuficiente e concorrência em cada transição.
Ao reabrir, A ou B estão completos. Conferir uso clínico de produto retirado e
protocolo materializado com alterações próprias. As atualizações não modificam
os bytes dos bancos privados nem perdem seus IDs ou fatos.

## 4. Implementação Mínima

Aplicar o codec aprovado numa cópia em staging, verificar e trocar atomicamente.
Limpar somente estados sem referências após fechar a ativação. Recuperar
interrupções sem promover parciais ou apagar base/objetos necessários.

## 5. Quality Gate

Na raiz, criar e executar:

```sh
cargo test -p vet-engine --test knowledge_updates
pnpm --filter vet-app test:run knowledge-updates
```

Percorrer o fluxo com Rails/worker temporários, contagem de bytes e queries reais.
Completar os [gates comuns](contracts.md#disciplina-e-gates-comuns).
Próxima: [H07](07-deployment.md).
