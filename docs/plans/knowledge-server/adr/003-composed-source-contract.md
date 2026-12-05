# ADR 003 — Fonte Composta E Contrato Fixado No Produtor

Status: contratos e invocação aprovados na [fase 02](../validation-02.md);
ativação operacional na fase 03.

## Decisão

A unidade de fonte combina `knowledge-taxonomies/` com exatamente um editorial,
`knowledge/` ou `knowledge-test/`. O contrato de autoria é definido em
`veterinary-clinic-data`, junto da implementação única de suas regras no pacote
Python `vet-knowledge`. Autoria e hub executam esse motor. O produtor fixa commit,
versão, hash do wheel, digest normativo, protocolo e dependências. Os schemas
fazem parte do pacote instalado. O runtime independe do checkout de dados.

Rails descobre e captura os arquivos originais das duas raízes. O inventário é
resultado técnico da operação, armazenado na revisão imutável. A autoria não
mantém inventários globais. DuckDB lê esses originais com tipos explícitos;
classificação e identidade usam os campos, não a árvore de pastas.

O [plano do motor](../../../../../veterinary-clinic-data/docs/plans/knowledge-validator/README.md)
entrega o artefato antes da fase 02 do servidor, que fixa/testa sua invocação e
os contratos de consumo. A captura, seus
consumidores e o builder são ativados conjuntamente na fase 03, com um único
formato aceito. Artefatos contratuais isolados não comprovam operação.

## Consequências

A base oficial e a de teste compartilham classificações e geram pacotes
independentes. Mudanças contratuais exigem atualização verificável do produtor.
Sincronização de nuvem, validação autoral e build operacional têm papéis próprios.
O hub não importa ferramentas ou código da pasta de dados montada em produção.
As regras autorais são do pacote; Rails mantém controles operacionais e verifica
os artefatos gerados. A [decisão de propriedade](../../../../../veterinary-clinic-data/docs/plans/knowledge-validator/adr/001-validator-ownership.md)
define essa fronteira e a atualização explícita do motor.

Contrato: [contracts.md](../contracts.md).
