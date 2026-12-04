# ADR 003 — Fonte Composta E Contrato Fixado No Produtor

Status: adotada para implementação nas fases 02/03.

## Decisão

A unidade de fonte combina `knowledge-taxonomies/` com exatamente um editorial,
`knowledge/` ou `knowledge-test/`. O contrato de autoria é definido em
`veterinary-clinic-data`; o produtor fixa commit, fingerprint e hashes dos
artefatos contratuais incluídos no hub. Suas cópias preservam os refs relativos
e não recebem edição manual independente. O runtime independe do checkout de dados.

Rails descobre e captura os arquivos originais das duas raízes. O inventário é
resultado técnico da operação, armazenado na revisão imutável. A autoria não
mantém inventários globais. DuckDB lê esses originais com tipos explícitos;
classificação e identidade usam os campos, não a árvore de pastas.

Os contratos e sua conformidade são fechados na fase 02. A captura, seus
consumidores e o builder são ativados conjuntamente na fase 03, com um único
formato aceito. Artefatos contratuais isolados não comprovam operação.

## Consequências

A base oficial e a de teste compartilham classificações e geram pacotes
independentes. Mudanças contratuais exigem atualização verificável do produtor.
Sincronização de nuvem, validação autoral e build operacional têm papéis próprios.
O hub não importa ferramentas ou código da pasta de dados montada em produção.

Contrato: [contracts.md](../contracts.md).
