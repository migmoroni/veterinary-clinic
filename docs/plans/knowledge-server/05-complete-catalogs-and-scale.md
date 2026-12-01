# Fase 05 — Acervo Completo E Escala

Dependência: [fase 04](04-markdown-and-media.md) aprovada.

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Reorganizar o acervo externo integralmente no contrato aprovado e concluir as
projeções de todos os domínios e seis idiomas. Preservar cobertura, IDs, relações,
hierarquias, traduções, seções e arquivos. Trabalhar na fonte externa atual;
não repetir cópia de branch nem introduzir um importador de formatos anteriores.

## 2. Contrato/Schema

Concluir campos, tabelas e índices com a matriz de consumidores. Registrar
inventário de cobertura e alterações editoriais intencionais. Definir limites de
linhas, valores numéricos, texto e mídia, além de orçamento de disco para revisão,
staging e saída. O perfil inicial de escala exige pelo menos 1 GiB de dados/textos
e 1 GiB de mídias sintéticas, com uma execução de um idioma e outra de seis.

Adotar inicialmente limite DuckDB de 512 MiB e pico agregado de 1 GiB para worker
e processo de transformação; medir web separadamente. A execução de seis idiomas
deve manter o orçamento, processando lotes/locales com memória limitada. Registrar
hardware, tempo, RSS e disco. Esses valores são metas, não resultados medidos;
qualquer revisão exige decisão registrada antes de repetir o aceite.

## 3. Teste

Executar o acervo real pelo servidor e conferir cobertura de cada domínio/idioma
contra o inventário da fonte. Executar também o perfil sintético em escala,
incluindo mídias compartilhadas e texto extenso. Provar que operações de status
da API continuam respondendo durante o build. Erro em um locale não publica um
conjunto incompleto e não altera releases anteriores.

## 4. Implementação Mínima

Completar SQL específico por domínio e contratos de autoria. Adaptar a auditoria
do acervo ao contrato canônico, removendo suas suposições substituídas sem manter
leitura dupla. Usar resultados em lotes, limites de memória e disco temporário;
não materializar o corpus inteiro em Ruby/Python nem duplicar mídia por idioma.

## 5. Quality Gate

```sh
bin/rails test test/integration/corpus_build_test.rb test/integration/scale_build_test.rb
```

O teste de escala gera o volume exigido e falha quando o orçamento é excedido;
não pode ser omitido pelo runner. A evidência complementar do acervo real registra
IDs de execução/revisão e relatório, sem copiar os dados para o Git. Completar
os gates comuns e a skill. Próxima fase: 06.

## Contrato Da Execução

O [perfil canônico](../../../apps/hub-server/contracts/corpus.md) fecha os limites,
o processamento em lotes e por idioma, o armazenamento temporário e as provas.
O [guia da fonte](../../knowledge-source.md) descreve autoria, selagem e auditoria.
O gate específico usa fontes sintéticas temporárias; a prova complementar lê o
acervo externo pelo mesmo servidor, sem credenciais ou banco do operador.
