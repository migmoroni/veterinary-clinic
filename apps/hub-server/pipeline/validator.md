# Validador Instalado No Hub

Escopo: componente presente no código. O [plano de recebimento](../../../docs/plans/knowledge-server/README.md)
atribui produção ao repositório dos dados e retira este componente do hub em H03;
o [mapa de aproveitamento](../../../docs/plans/knowledge-server/phase-02-review.md) orienta a mudança.

O runtime fixado está em [validator.lock.json](validator.lock.json): wheel
`vet-knowledge 0.1.0`, commit completo, SHA-256, identidade normativa, nove
recursos do protocolo, oito dependências e seus artefatos. Os pins de instalação
estão em [validator-requirements.txt](validator-requirements.txt), incluído por
`requirements.txt`. Python é 3.14.10 / Linux x86_64. O wheel DuckDB também tem
[lock de bytes](duckdb-wheel.lock.json), compatível via abi3 com esse Python.

O hub usa o pacote instalado normalmente em `pipeline/.venv`, sem editable,
PYTHONPATH, checkout irmão importável, downloads ou instalação durante os gates.
O código e schemas autorais não são copiados para Ruby. `ValidatorContract` lê os
recursos instalados e confere seus hashes antes de usar o protocolo JSON Schema.
JSONSchemer valida o transporte; as regras de conteúdo são executadas pelo pacote.

## Preparo Explícito E Offline

Os artefatos binários e os exemplos não ficam no Git do app. O pacote é produzido
nos dados e entregue numa pasta local verificada, com `delivery.json`, `wheels/`,
`runtime.txt` e `conformance.zip`. Obter ou construir esses arquivos é preparo
do operador, anterior ao build da imagem e aos gates. Um pin ausente ou diferente
falha; não há busca de outra versão ou instalação automática.

Com a entrega local e o wheel DuckDB já disponíveis, a partir de `apps/hub-server`:

```sh
mise exec -- python script/prepare_validator_artifacts.py \
  --delivery /caminho/veterinary-clinic-data/.work/package/delivery \
  --examples /caminho/veterinary-clinic-data/authoring/examples \
  --regulation-example /caminho/veterinary-clinic-data/tests/fixtures/reading-regulation \
  --duckdb-wheel /caminho/duckdb-2.0.1-cp312-abi3-manylinux_2_27_x86_64.manylinux_2_28_x86_64.whl
```

Esse comando copia somente artefatos com tamanho/hash iguais aos locks e cria
o ZIP determinístico dos exemplos originais. Não lê os acervos editoriais nem
instala pacotes. O corpus de conformidade da entrega permanece separado do wheel.
`validator-fixtures.lock.json` fixa ambos os arquivos de teste e suas 12 composições.
Os gates copiam/executam esses casos em diretórios temporários, com rede e acesso
ao checkout de dados negados por auditoria no processo de conformidade.

A instalação é uma ação separada que exige o checkpoint da skill. Depois da
autorização, com o ambiente virtual preparado, a partir de `pipeline/`:

```sh
.venv/bin/python -m pip --isolated install --no-index --find-links .artifacts/validator --only-binary=:all: --require-hashes --no-deps --force-reinstall -r requirements.txt
```

As ferramentas de desenvolvimento usam `requirements-dev.txt`, separadamente.
Os artefatos descritos aqui atendem à instalação local existente. O plano
de duas imagens coloca Python/DuckDB no produtor e somente contratos de saída
no hub. O preparo de cada imagem e seu ensaio pertencem a P07/H07.

## Processo Supervisionado

`Knowledge::ValidatorProcess` oferece `describe`, `authoring` e `publication`.
Recebe raiz/cwd/saída confiáveis do worker; nenhuma requisição HTTP escolhe comando
ou caminho. O launcher Linux arma `PR_SET_PDEATHSIG`, confere Python/plataforma e
versões dos nove pacotes, e executa o módulo instalado com `-I -B`. Não recebe
segredos, PYTHONPATH ou ambientes de Bundler. A perda do pai é conferida também
após armar o sinal, cobrindo a corrida de inicialização.

O pedido segue por stdin, limitado a 32 MiB. Cem mil IDs de 200 caracteres cabem
nesse transporte. Stdout tem 64 MiB e stderr 64 KiB independentes. Timeout é de
600 segundos, RSS somado worker/filho de 1 GiB e espaço virtual do filho de
4 GiB; arquivos do filho têm limite de 512 MiB. O processo possui grupo próprio,
encerrado e aguardado em falha ou cancelamento. Limites estão em
[validator-limits.json](validator-limits.json).

Status, exit code, identidade, perfis e modo precisam corresponder ao pedido.
Fonte inválida retorna os diagnósticos do motor; não se converte em falha interna
nem sucesso. Um resultado válido ou inválido completo é gravado atomicamente em
`validator-result.json` no staging privado, incluindo o marcador de excesso e
arquivo/pointer/linha/coluna/ID quando presentes. Falhas de processo não substituem
um relatório completo por bytes parciais. Stderr e stack traces não viram erros
da API. Esta invocação tem aceite isolado e é retirada do hub em H03.

Os novos contratos operacionais e o DDL estão no
[contrato da fase 02](../../../../veterinary-clinic-data/docs/knowledge-sqlite-contract.md).
O produtor aproveita contratos/provas pertinentes; H03 substitui a operação
autoral do hub pelo recebimento de pacotes e remove esta dependência.
