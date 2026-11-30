# Fase 09 — Atualização Incremental No App

Dependência: [fase 08](08-app-consumption.md) aprovada.

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Completar descoberta → seleção → download → verificação → aplicação em staging
→ ativação → limpeza. O servidor local publica A e B; o app instalado sem
catálogo baixa e instala A, registra uma referência privada e chega a B
transferindo o delta e somente mídias ausentes, sem nova build do executável.

## 2. Contrato/Schema

Definir estado de instalação persistente e recuperação após cada transição.
Reservar espaço para base, staging, delta e objetos novos. Ativar SQLite e mídias
como conjunto coerente, com fechamento/reabertura de conexões. Retenção considera
todos os idiomas instalados. Validar origem/redirects, limites, sequência contra
replay e prova de integridade final específica do formato escolhido.

## 3. Teste

Provar A → B → C, repetição sem downloads redundantes, troca de idioma e base fora
da janela. Contar requests/bytes: no caso incremental suportado, o SQLite completo
de B não é baixado. Injetar queda, corrupção, falta de disco e concorrência em cada
transição; ao reabrir, A ou B estão completos. Referências clínicas e bytes privados
permanecem preservados durante a atualização isolada.

## 4. Implementação Mínima

Aplicar o único codec aprovado em cópia de staging e verificar o resultado antes
da troca. Selecionar snapshot somente nos casos previstos, com motivo observável.
Objetos já verificados podem ser reutilizados; parciais não contam como válidos.
Não apagar mídia ainda referenciada ou a base necessária para recuperação.

## 5. Quality Gate

Na raiz do repositório:

```sh
cargo test -p vet-engine --test knowledge_updates
pnpm --filter vet-app test:run knowledge-updates
```

O teste inicia Rails/worker temporários e percorre o fluxo completo com contagem
de bytes, falhas e queries finais. Completar os gates comuns e a skill. Esta fase
encerra a entrega funcional local; a próxima etapa é o
[empacotamento e ensaio local da fase 10](10-deployment.md), antes da VPS.
