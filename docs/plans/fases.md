# Planos Do Projeto

## Trabalho Atual — Comece Aqui

O [roteiro de conteúdos: DuckDB, Rails e app](knowledge-server/README.md)
orienta o trabalho da branch `knowledge-duckdb`. A fonte reformada e seus
contratos estão no repositório `veterinary-clinic-data`. A base Rails está
implementada; a integração da fonte composta com o produtor é a próxima entrega.

**Começar pelo [motor único de validação — fase 01](../../../veterinary-clinic-data/docs/plans/knowledge-validator/01-package-contract.md), no repositório de dados.**
Após a entrega desse pacote, retomar a [fase 02 do servidor](knowledge-server/02-source-revisions.md).
Depois, ativar captura/build e comprovar editoriais, mídia, idiomas e escala pelo
servidor. O formato incremental depende dessas provas. O
[state](knowledge-server/state.md) registra o aceite de cada fase.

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
