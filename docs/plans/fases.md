# Planos Do Projeto

## Trabalho Atual — Comece Aqui

**Executar [P01 — Organização modular, acervos e contratos](../../../veterinary-clinic-data/docs/plans/knowledge-producer/01-producer-contract.md)
no repositório `veterinary-clinic-data`.**

O [plano do produtor](../../../veterinary-clinic-data/docs/plans/knowledge-producer/README.md)
reúne motor Python, validação, DuckDB, SQLite, mídia, deltas e sua imagem Docker.
A P01 organiza o monólito modular e os três acervos em `data/`, com gates próprios.
Depois de P01–P07, executar H02–H07 do
[hub de conhecimento](knowledge-server/README.md): recebimento, publicação,
consumo/atualização no app e ensaio das duas imagens na máquina local.

O validador e a infraestrutura Rails têm aceite. O
[aproveitamento da fase 02](knowledge-server/phase-02-review.md) preserva as
provas úteis; o [state do produtor](../../../veterinary-clinic-data/docs/plans/knowledge-producer/state.md)
e o [state do hub](knowledge-server/state.md) registram a implementação pendente.
VPS e CI de executáveis permanecem iniciativas futuras.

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
