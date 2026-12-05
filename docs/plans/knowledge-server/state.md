# Estado Do Servidor De Conhecimento

Atualizado em: 2026-12-04.

## Próxima Ação

Executar [03 — Captura composta e build DuckDB](03-duckdb-build.md), usando o
[contrato SQLite aprovado](sqlite-contract.md), a matriz e o invocador instalado.
Ativar captura/build juntos, adaptar os consumidores envolvidos e remover as
regras autorais Ruby substituídas. O gate exige API, Solid Queue, processo e
SQLite reais. Delta depende do aceite completo da fase 05.

Contexto: este state, [índice](README.md), [contratos](contracts.md),
[aceite 02](validation-02.md) e [ADR 003](adr/003-composed-source-contract.md).

## Contratos E Dependência Verificados

- Fonte: `knowledge-taxonomies` com exatamente um editorial, `knowledge` ou
  `knowledge-test`. JSON, Markdown e mídia permanecem originais.
- `vet-knowledge 0.1.0`, protocolo 1 e 13 perfis. Código do commit
  `50d6d088ac6c1011408ad86845b8beaca90f1c64`, wheel de 106.548 bytes, SHA-256
  `748b0a664a46703b5df1a510368f16185cc46841766bd34e14b010ebcd08201a`.
- Identidade, oito dependências, nove recursos do protocolo e hashes fixados em
  [validator.lock.json](../../../apps/hub-server/pipeline/validator.lock.json).
  Instalações regulares preparadas offline após autorização, sem import do checkout.
- Invocador com identidade fechada, stdin 32 MiB, stdout 64 MiB, stderr 64 KiB,
  timeout 600 s e RSS somado worker/filho de 1 GiB. Pedido de 100 mil IDs provado.
  Diagnósticos completos são persistidos atomicamente; falhas operacionais são distintas.
- SQLite proposto versão 2: 81 tabelas STRICT, FKs tipadas/qualificadas, 286
  mapeamentos e 100 consultas verificáveis. Uma única fonte SQL durante o gate;
  a fase 03 a move para o caminho canônico do produtor, sem cópia paralela.
- Decimais usam coeficiente/expoente exatos. A prova lê JSON original, relaciona
  dados no DuckDB e conserva todos os dígitos no SQLite. Folhas numéricas não
  passam pela conversão JSON/DOUBLE do DuckDB; não há corpus intermediário.
- Payloads fechados de captura, revisão e seleção incluem as raízes, registro de
  seções, LICENSE e identidade do motor. Digest lógico é separado da proveniência.
- Direitos: taxonomias/teste CC BY-SA 4.0; knowledge CC BY-NC-SA 4.0; fontes e
  recursos preservam suas licenças e atribuições próprias.

O [contrato dos dados](../../../../veterinary-clinic-data/docs/knowledge-source-contract.md)
e seu [motor entregue](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/state.md)
são canônicos. Fingerprint do handoff dos dados:
`27f892273b46cd8bb0b9fabddcc4c2e7d7fd547eeee2218f15fdf54bc6635dad`.
O teste possui 3.148 entidades; o oficial, 3.598, com lacunas conhecidas e seleção
publicável explícita. Escala/leitura dos dados não aprova o produtor novo no hub.

## Infraestrutura E Limites Do Aceite

API Rails, autenticação, Active Record, SQLite operacional e Solid Queue reais
estão verificados. O invocador do pacote e os contratos têm aceite; a ativação da
captura/build com os 13 perfis pertence à fase 03. Documentos/mídia e escala do
produtor inteiro têm aceites nas fases 04/05.

Ruby 4.0.10, Rails 8.1.4.1, Bundler/RubyGems 4.0.20, Python 3.14.10 e DuckDB 2.0.1
estão fixados. A validação geral passou nos 14 comandos: 211 Vitest, 43 Rust e
143 Rails / 9.047 assertions, sem falhas, erros ou skips.
Há ainda 12 testes Python, Ruff e mypy estrito em PASS. Detalhes no [aceite](validation-02.md).

O [inventário do app](app-consumers.md) registra referências textuais públicas,
constraints atuais de UUID no banco privado e templates independentes. A fase 08
adapta DDLs canônicos/tipos/consultas; não converte bancos existentes por inferência.
O app é compilado sem catálogo e o obtém depois, por idioma. VPS, CI do executável
e distribuição em R2 são iniciativas futuras separadas.

## Fases

| Fase | Estado | Prova |
| --- | --- | --- |
| 01 — Base Rails | Concluída | API, autenticação, banco vazio e fila persistente reais |
| Motor único — plano nos dados | Concluído | Pacote instalado, reproduzível e entregue |
| 02 — Contratos da fonte e SQLite | Concluída | [Dependência, conformidade, matriz e DDL](validation-02.md) |
| 03 — Captura e build DuckDB | Pendente; próxima | API → fila → snapshot composto → SQLite atual |
| 04 — Editorial e mídia | Pendente | Páginas taxonômicas, recursos, variantes e direitos |
| 05 — Acervos, idiomas e escala | Pendente | Dois editoriais separados, seis locales e orçamento completo |
| 06 — Delta | Pendente | Codec escolhido e A → B → C verificado |
| 07 — Publicação | Pendente | Manifesto assinado e bytes imutáveis por HTTP |
| 08 — Consumo no app | Pendente | Build sem conteúdo, obtenção, consultas e templates independentes |
| 09 — Atualização no app | Pendente | Delta, recuperação e histórico privado preservado |
| 10 — Docker/Kamal local | Pendente | Imagem, web/worker e fluxo completo com volumes persistentes |

Decisões: [001](adr/001-rails-owns-pipeline.md), [002](adr/002-local-container-packaging.md),
[003](adr/003-composed-source-contract.md) e [004](adr/004-catalog-and-private-references.md).
Cada fase registra seu aceite. Sem migrations, compatibilidade de contratos ou
instalação de dependência sem o checkpoint aplicável.
