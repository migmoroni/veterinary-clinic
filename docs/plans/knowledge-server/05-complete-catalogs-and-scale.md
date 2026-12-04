# Fase 05 — Acervos, Idiomas E Escala Pelo Servidor

Estado: pendente. Dependência: [04](04-markdown-and-media.md) aprovada.
Ler [state](state.md) e [contratos](contracts.md).

## 1. Especificação

Comprovar o produtor completo sobre a fonte reformada. Executar separadamente
os dois editoriais com a mesma base de taxonomias, sem reorganizar ou enriquecer
a autoria. O teste inteiro precisa gerar pacotes nos seis locales. O oficial
é validado como autoria e por seleções publicáveis explícitas.

## 2. Contrato/Schema

Fechar cobertura por perfil/campo/relação e confronto com os SQLite. Os seis
idiomas são `pt-BR`, `pt-PT`, `gn-PY`, `en-US`, `es-ES`, `fr-FR`, sem fallback.
Registrar as lacunas oficiais separadamente dos critérios técnicos do produtor.

Antes de medir, fixar cenários, hardware, tempo, disco, RSS e contagens. O ensaio
operacional exige pelo menos 1 GiB de dados/textos e, em cenário separado, 1 GiB
de mídias com dois mil arquivos pequenos. Executar um locale e seis locales.
A fonte autoral mantém seus limites por arquivo/composição; gerar pelo menos
50 mil entidades para o cenário de dados, respeitando o teto de 100 mil.

DuckDB começa limitado a 512 MiB e RSS agregado de worker/filho a 1 GiB.
Processar locales e resultados em lotes. Medir web separadamente e contabilizar
snapshot, staging, spill, objetos e saída. Orçamento é definido antes do teste;
exceder um limite não autoriza aumentá-lo para aprovar a mesma execução.

## 3. Teste

Solicitar captura/build pela API/worker para as fontes externas somente leitura,
com estado/credenciais temporários. Conferir IDs, atributos, números, relações,
páginas taxonômicas, recursos, fontes e idioma contra o inventário capturado.

O teste sintético cria os volumes completos fora do Git e usa o mesmo produtor.
Provar limites, limpeza e status responsivo durante trabalho. Falha no sexto
locale não registra conjunto parcial nem altera uma release já concluída.
Uma edição de texto, fato neutro ou mídia muda somente as unidades correspondentes.

## 4. Implementação Mínima

Completar cobertura, índices e limites; medir os processos reais. O gerador de
fixtures produz diretamente o modelo de autoria. Não reduzir volumes, ignorar
campos, usar outra forma de entrada ou executar somente o script Python para o aceite.
A prova de leitura/escala do repositório de dados é referência de entrada,
não substituto da medição do servidor completo gerando SQLite e objetos.

## 5. Quality Gate

Em `apps/hub-server`:

```sh
mise exec -- bin/rails test test/integration/corpus_build_test.rb test/integration/scale_build_test.rb
```

Exigir volume e orçamento inteiros, sem casos ignorados. Registrar revisão,
execuções, locales, cobertura, duração, RSS e espaço. Limpar somente fixtures e
estado temporários. Completar os [gates comuns](contracts.md#disciplina-e-gates-comuns).
Próxima fase: [06](06-incremental-format.md).
