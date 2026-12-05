# H05 — Consumo Do Pacote No App

Estado: pendente. Dependência: [H04](04-publication.md) aprovada.
Ler [state](state.md), [contratos](contracts.md) e [ADR 004](adr/004-catalog-and-private-references.md).

## 1. Especificação

Substituir a geração interna pelo pacote pronto. O app é compilado/empacotado
sem catálogo, sem acervo e sem depender do servidor. Após instalar, seleciona e
obtém o conteúdo compatível no locale escolhido, mantendo uso offline do pacote válido.

Adaptar catálogo, pesquisa, classificações, geografia, produtos, substâncias,
condições, páginas taxonômicas, protocolos, fontes, mídia e referências clínicas.
A matriz do produtor verificada em H02 orienta tipos, queries, repositories,
serviços e componentes.

## 2. Contrato/Schema

Fechar descoberta, download em staging, assinatura, hashes, validação, ativação e
abertura somente leitura. Estados: ausente, baixando, verificando, pronto e falha.
Troca de idioma tem seleção/instalação explícitas. Funções independentes do
catálogo permanecem utilizáveis quando ele falta.

IDs globais e IDs locais qualificados mantêm seus espaços. Uma referência privada
não resolvida no pacote ativo mantém o histórico e apresenta indisponibilidade;
não aponta a outra entidade nem é apagada. Fechar a apresentação e as restrições
de novas ações clínicas sem o conteúdo necessário. Não criar FK entre arquivos.

Aplicar clinical materializa IDs, estrutura, ordem e períodos no banco privado.
A origem do molde pode ser registrada como proveniência, sem controlar instâncias.
A instância pode ser editada conforme a função do app e independe do catálogo após criar.

Revisar DDLs canônicos, tipos e constraints locais quando a integração exigir.
Não criar migrations nem converter bancos existentes. Se preservar dados exigir
conversão, apresentar a dependência ao usuário antes de executar essa parte.

## 3. Teste

Buildar/empacotar sem acervo nem servidor e inspecionar o executável: nenhum
SQLite, JSON ou mídia editorial inicial. Em perfil novo, iniciar offline e
conferir estado ausente. Depois obter o pacote pela API real, consultar todos os
domínios, renderizar páginas/mídia e registrar uso clínico de um produto por um pet.
Reiniciar offline e conferir consultas e fatos registrados.

Retirar um produto e uma classificação de uma release; o histórico conserva IDs
sem referências resolvidas para entidades incorretas. Aplicar um protocolo,
editar sua instância e atualizar/retirar o molde: a organização privada permanece.
Cobrir locale ausente, pacote incompatível/corrompido, disco, rede, concorrência e
reinício em cada etapa. Atualização pública isolada não altera bytes privados.

## 4. Implementação Mínima

Adaptar engine/storage, tipos, queries, app-services e componentes. Implementar
instalação e resolução de mídia pelo contrato publicado. Remover geração interna,
seeds públicos, imports editoriais e caminhos substituídos de mídia pública.
Preservar mídia privada e configurações. Não manter aliases, fallback ou leitura dupla.

## 5. Quality Gate

Na raiz, criar e executar:

```sh
cargo test -p vet-engine --test knowledge_installation
pnpm --filter vet-app test:run knowledge-consumption
```

Exigir produtor real preparando artefatos fora do hub e servidor/worker reais
recebendo/publicando esses pacotes. O runtime do hub não recebe fonte ou Python.
Registrar prova do executável sem conteúdo, primeira obtenção, consultas e uso offline.
Completar os [gates comuns](contracts.md#disciplina-e-gates-comuns).
Próxima: [H06](06-incremental-updates.md).
