# Fase 06 — Formato De Atualização Incremental

Dependência: [fase 05](05-complete-catalogs-and-scale.md) aprovada.

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Escolher um único formato de delta com evidência entre releases produzidas pelo
servidor. Comparar patch binário com um codec mantido e changeset SQLite Session.
O engine já declara `rusqlite` com `session`, mas isso não decide a escolha.
A pesquisa e a autorização de dependências precedem os experimentos.

## 2. Contrato/Schema

Definir base, destino, locale, schema, formato e prova de integridade final. Patch
binário exige bytes exatos. Changeset exige uma definição autenticada e completa
de equivalência lógica, sem pressupor igualdade física dos arquivos. Session
possui restrições de PKs e tabelas virtuais; verificar o DDL à luz da
[documentação oficial](https://sqlite.org/sessionintro.html).

Se a escolha for lógica, a prova deve cobrir schema, tabelas, valores e ordem
canônica sem omitir dados. Definir representação de nulos, texto e números e a
identidade usada como base do próximo delta. Se for binária, medir a estabilidade
das páginas e da exportação. Nenhuma abordagem pode aceitar uma base só porque
ela declara a versão esperada; a prova precisa verificar o conteúdo correspondente.

Começar com delta da release imediatamente anterior no mesmo schema; primeira
instalação, base fora da janela e mudança de schema usam snapshot compatível.
Delta maior que snapshot também usa snapshot. Não criar migrations nem aproveitar
o protocolo de replicação privada do app para conteúdo público.

## 3. Teste

Produzir A/B/C pelos jobs do servidor: nenhuma alteração, aproximadamente 0,1%
de linhas alteradas, uma tradução, uma mídia e apenas reordenação da descoberta.
Comparar bytes transferidos com a mesma política de compressão, tempo, memória
e comportamento sob base inválida. No caso de pequena alteração, exigir delta
menor que 25% do snapshot e aplicação com RSS até 512 MiB no perfil de 1 GiB.
Registrar estabilidade física separadamente da identidade lógica.

## 4. Implementação Mínima

Guardar o experimento e suas medições em testes reproduzíveis. Escolher um formato,
registrar um ADR curto e remover a alternativa do caminho de produção. Acrescentar
a geração do delta ao fluxo do worker; não criar endpoint ou job que gere um
delta sob demanda para cada cliente.

## 5. Quality Gate

```sh
bin/rails test test/integration/delta_build_test.rb
```

O teste aplica o resultado com o codec/biblioteca real do consumidor, verifica
A → B → C e os limites definidos. Caso nenhuma alternativa cumpra o contrato,
registrar a causa e resolver a decisão antes de avançar. Completar os gates
comuns e a skill. Próxima fase: 07.
