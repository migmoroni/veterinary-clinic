# H04 — Publicação E Distribuição

Estado: pendente. Dependência: [H03](03-package-reception.md).
Ler [state](state.md), [contratos](contracts.md) e o contrato de artefatos recebido.

## 1. Especificação

Publicar releases recebidas e verificadas por idioma/compatibilidade. O hub
assina o manifesto público e serve bytes prontos. Descoberta, publicação e
download não executam o produtor. O destino inicial é armazenamento/HTTP locais.

## 2. Contrato/Schema

Fechar promoção, canal, sequência, manifesto público, snapshots/deltas/objetos,
hashes, bytes, direitos e respostas para locale ausente, incompatibilidade ou
nenhuma atualização. Diferenciar manifesto de entrega e de publicação.

Escolher assinatura assimétrica e biblioteca mantida mediante fontes primárias
e autorização de dependências. Fechar bytes canônicos e confiança de teste/
produção. Bearer administrativo e chave de assinatura têm funções distintas;
o app recebe chave pública, o produtor não recebe a privada.

Receber não publica. Promoção exige conjunto completo e rotas de atualização
válidas. Retenção conserva bases/destinos/objetos necessários. A publicação
de origem demonstrativa é explícita, sem convertê-la em oficial.
Fechar filesystem/transação e recuperação sem transação distribuída presumida.

## 3. Teste

Receber A/B/C produzidos externamente, publicar, repetir e interromper cada
transição; o canal válido permanece acessível. Cobrir concorrência, assinatura
inválida, replay, pacote incompleto, corrupção e caminhos arbitrários.

Transferir bytes reais por HTTP com Range/retomada, ETag, limites e hashes.
Conferir que download/status continuam funcionando durante recebimento, que
nenhuma rota enfileira geração e que retenção preserva deltas anunciados.
Testes usam Rails/worker reais sem fonte ou dependência Python.

## 4. Implementação Mínima

Usar controllers, serviços, locks/transações Rails e artefatos registrados.
Separar inbox/staging de downloads. Documentar assinatura local e gestão de
chaves sem segredos no Git/logs. Selecionar somente rotas de delta recebidas.

## 5. Quality Gate

```sh
mise exec -- bin/rails test test/integration/publications_test.rb test/integration/artifact_downloads_test.rb
```

Executar em `apps/hub-server`, com bytes/assinatura reais e casos de falha.
Completar os [gates comuns](contracts.md#disciplina-e-gates-comuns).
Próxima: [H05](05-app-consumption.md).
