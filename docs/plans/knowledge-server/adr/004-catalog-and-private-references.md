# ADR 004 — Catálogo Localizado E Referências Privadas

Status: adotada para o contrato do produtor e implementação em H02/H05/H06.

## Decisão

Cada idioma selecionado recebe um SQLite com os domínios e classificações do
pacote. IDs globais são preservados; subitens têm identidade qualificada pelo
proprietário. Relações pesquisáveis usam tabelas e constraints. Markdown,
páginas de taxonomia e descritores de recursos integram esse catálogo; bytes de
mídia são objetos externos imutáveis. P01 mantém o DDL e a precisão numérica nos dados; H02 verifica o kit recebido.

O banco privado guarda referências lógicas aos IDs públicos. Retirar conteúdo
não apaga o ID nem o fato clínico registrado. A resolução informa indisponibilidade
quando o pacote ativo não contém o destino e não inventa outro destinatário.
A atualização pública preserva os bytes do banco privado; não há FK entre arquivos.

Clinical fornece templates. Sua aplicação cria IDs, etapas, períodos e estrutura
privados, editáveis conforme as regras do app. A identidade do template pode
registrar proveniência, sem governar as instâncias. Atualizar/retirar o catálogo
não reorganiza um protocolo já aplicado.

## Consequências

Compatibilidade do schema e formato é explícita; uma troca de schema usa outro
snapshot compatível. O app instala conhecimento após obter o executável e mantém
uso offline do pacote válido. Divergências que exijam converter bancos privados
são apresentadas ao usuário; essa conversão não faz parte da integração implícita.

Contrato: [contracts.md](../contracts.md).
