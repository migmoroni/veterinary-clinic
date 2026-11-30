# Acervo Externo De Conhecimento

## Localização

O acervo editorial completo vive fora do repositório de código:

```text
proprios/
  veterinary-clinic/             código, contratos, planos e testes
  veterinary-clinic-data/
    knowledge/                  entidades, taxonomias, textos e mídias
```

`veterinary-clinic-data` é a pasta sincronizada pela solução de nuvem do operador.
JSON, Markdown, padrões editoriais e mídias pertencem ao mesmo acervo. Não há
cópia canônica em `veterinary-clinic/data` nem necessidade de versionar esse acervo
no Git. A regra `/data/` no `.gitignore` evita reintroduzir arquivos nesse caminho.

Os dados já presentes no histórico Git não são removidos por essa mudança de
localização. Reescrita de histórico não faz parte desta tarefa.

Schemas técnicos, DDL, SQL de projeção e testes pertencem ao repositório de código.
Fixtures de teste são pequenas e sintéticas; não contêm uma cópia do acervo real.
Padrões editoriais como `_standards/sections.json` acompanham os dados externos.

## Auditoria Disponível

Executar a partir de `veterinary-clinic`:

```sh
pnpm knowledge:audit -- --source ../veterinary-clinic-data/knowledge
```

O caminho é obrigatório. Pode ser absoluto ou relativo ao diretório de execução;
a ferramenta não procura uma fonte alternativa no repositório. Isso permite
usar outro local de sincronização na máquina do servidor.

Atualizações explícitas dos arquivos derivados do acervo:

```sh
pnpm knowledge:audit -- --source ../veterinary-clinic-data/knowledge --write-inventory
pnpm knowledge:audit -- --source ../veterinary-clinic-data/knowledge --write-report
```

A execução sem essas opções apenas lê a fonte. Os arquivos derivados ficam junto
ao acervo externo. O auditor valida o formato de autoria presente; não gera SQLite.

## Contrato Do Pipeline Planejado

1. Sincronizar e materializar localmente todo o acervo necessário, incluindo os
   bytes de arquivos que o serviço de nuvem disponibiliza sob demanda.
2. Solicitar pela API Rails a captura e validação da fonte; o job fecha uma revisão
   estável em staging local, verificando os arquivos e seus hashes.
3. Solicitar o build pela API; o worker executa DuckDB sobre essa captura e gera
   SQLite por idioma, objetos de mídia e deltas fora da árvore editorial sincronizada.
4. Publicar pelo Rails os artefatos finalizados para instalação e atualização no app.

O formato da revisão de fonte, seus manifestos e sua validação pertencem à
[fase 02 — Acervo e captura pela API](plans/knowledge-server/02-source-revisions.md).
Um commit do código não identifica uma revisão dos dados externos. O build registra
a versão das ferramentas e a identidade verificável da captura de entrada.

Saídas e temporários usam a raiz operacional configurada no servidor, fora da
raiz de entrada. O build não modifica a autoria nem implementa sincronização com
Google Drive, Dropbox ou outro serviço. A pasta precisa estar pronta antes da
captura; alterações durante ela impedem a geração de uma release.

O fluxo completo está no [plano do servidor de conhecimento](plans/knowledge-server/README.md),
começando pela API Rails local. A ferramenta disponível nesta etapa é o auditor
do acervo externo.
