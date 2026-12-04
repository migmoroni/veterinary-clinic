# Fase 04 — Páginas, Documentos E Mídias

Estado: pendente. Dependência: [03](03-duckdb-build.md) aprovada.
Ler [state](state.md) e [contratos](contracts.md).

## 1. Especificação

Fechar a cobertura editorial do pacote: páginas de objetos e classificações,
resumos, documentos, seções, fontes e recursos multimídia. A propriedade do
conteúdo é o ID da entidade, independentemente da pasta ou domínio.

## 2. Contrato/Schema

Mapear o envelope editorial vigente, seus documentos por locale, IDs locais,
seções e referências para o SQLite. Adotar o perfil Markdown validado pelo pacote
`vet-knowledge` e definir a representação pronta para o app, preservando o original.
Links, seções, fontes e recursos autorais são validados pelo motor. Commonmarker
2.10.1 pode preparar a exibição, usando as regras aprovadas e proteção da saída.
Não reimplementar a validade autoral no renderer.
HTML autoral é apresentado como texto literal; não vira embed nem é executado.
As regras e exemplos do contrato editorial da fonte são casos de conformidade.

Recursos preservam identidade local, natureza, uso, variantes, MIME, textos
alternativos, criadores, fontes, licença e direitos. O pacote valida os formatos
autorais. O hub confere bytes/hashes e segurança dos objetos produzidos; manter
Marcel 1.2.1 apenas se exercer uma responsabilidade própria nessa verificação,
removendo dependências sem uso. Qualquer dependência adicional
é revisada antes da instalação. Não implementar parser ou transcoder próprio.

Bytes são objetos imutáveis compartilhados por SHA-256. Documentos e descritores
permanecem no SQLite do locale. O manifesto externo permite comprovar conjunto,
hashes, tamanho e disponibilidade antes de fechar a release.

## 3. Teste

Exercitar páginas de `life.taxon`, `breeds`, MeSH, ChEBI e conceitos regulatórios,
além dos objetos editoriais. Uma classificação publica sua página sem exigir
objetos editoriais correspondentes. Documento de um pai não preenche o filho.

Criar mídia sintética temporária para cada natureza/variante admitida; cobrir
locale neutro/específico, dois proprietários com IDs locais iguais, arquivo
compartilhado, mudança de uma variante, ausência de direitos, MIME falso,
referência quebrada, symlink e interrupção. Verificar SQLite e bytes pelos caminhos
reais do pacote, sem depender de mídia versionada no monorepo.

## 4. Implementação Mínima

Adaptar os serviços editoriais e de objetos existentes ao envelope atual e aos
resultados/APIs de inspeção do motor, com processamento limitado por proprietário.
Fechar renderização, projeções, índices e verificações pelo mesmo fluxo de build.
Copiar/conferir em blocos, sem agregar arquivos em memória ou duplicar por idioma.
Distribuir fontes, edições e atribuições, inclusive das taxonomias compartilhadas.

## 5. Quality Gate

Em `apps/hub-server`:

```sh
mise exec -- bin/rails test test/integration/editorial_build_test.rb test/services/media_integrity_test.rb test/services/editorial_contract_test.rb test/services/markdown_document_test.rb test/services/editorial_projection_test.rb
```

Completar os [gates Python e gerais](contracts.md#disciplina-e-gates-comuns).
Aceite exige SQLite, documentos e objetos coerentes. Próxima fase: [05](05-complete-catalogs-and-scale.md).
