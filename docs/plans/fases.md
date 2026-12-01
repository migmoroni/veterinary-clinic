# Planos Do Projeto

## Trabalho Atual — Comece Aqui

O [roteiro de conteúdos: DuckDB, Rails e app](knowledge-server/README.md)
concentra o trabalho da branch `knowledge-duckdb`. As fases 01 — API Rails local,
02 — Acervo e captura pela API, 03 — Build DuckDB pelo worker,
04 — Markdown e mídia e 05 — Acervo completo e escala estão concluídas.
A próxima execução é a
[**fase 06 — Formato incremental**](knowledge-server/06-incremental-format.md).

## Demais Iniciativas Do Projeto

A lista abaixo é uma visão geral do projeto, não a ordem de execução do trabalho
de conteúdos. Cada iniciativa mantém seu próprio escopo.

1. refatorar o modelo monolítico atual para monólito modular;

2. em `packages/core-local/src/sqlite`, versionar cada banco SQLite de forma independente e depois separar operação que cria bancos, operação que migra bancos e conjuntos de tabelas por banco/perfil de app, mantendo o schema de domínio atual:
   [sqlite-modular-refactor-plan.md](sqlite-modular-refactor-plan.md)

3. usar pnpm, o lockfile único e os scripts públicos presentes no workspace para desenvolvimento, testes e builds.

4. conteúdos públicos: acervo externo, DuckDB, hub Rails e app seguem o roteiro
   único indicado acima. A [distribuição do executável](future/app-distribution/README.md)
   fica para uma iniciativa futura independente: GitHub Actions → Cloudflare R2
   → downloads pelo site.

5. refatorar `medical_records` para o novo modelo que segue os padrões de mercado:
   [medical-records-timeline-refactor.md](medical-records-timeline-refactor.md)

6. planejar intercâmbio FHIR como formato geral de `distribution`:
   [fhir-interchange-distribution-plan.md](fhir-interchange-distribution-plan.md)

7. desenvolver sistema de conta de administrador e contas de usuários com suas permissões;

8. adicionar criptografia aos bancos usando, como base para a cifra gerada, o PIN do usuário administrador.
