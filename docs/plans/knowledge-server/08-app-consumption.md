# Fase 08 — App Consumindo O Pacote Pronto

Dependência: [fase 07](07-publication.md) aprovada.

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Substituir funcionalmente a geração interna do catálogo pelo consumo dos artefatos
do Rails. Adaptar todos os consumidores, incluindo catálogo, pesquisa, protocolos,
taxonomias, geografia e resolução de mídia. O app é compilado e empacotado sem
catálogo de conhecimento e sem depender de uma release disponível no servidor.

Após a instalação, o app descobre pelo manifesto e obtém o pacote compatível
necessário para o idioma escolhido. A primeira obtenção baixa o SQLite completo
e todas as mídias necessárias; seu uso offline fica disponível após verificar e
ativar esse conjunto. Definir ausência de pacote, primeira obtenção e troca de
idioma, mantendo utilizáveis as funções que não dependem do catálogo.

## 2. Contrato/Schema

Criar contratos de leitura/instalação no engine e nas fronteiras TypeScript.
Definir abertura somente leitura, seleção do catálogo ativo e resolução de assets
pelos descritores do mesmo SQLite. A instalação usa staging, valida assinatura,
hashes e relações, fecha conexões, ativa o conjunto e invalida caches.

Definir estados observáveis de pacote ausente, download, verificação, pronto e
falha, com possibilidade de nova tentativa. A seleção usa idioma, compatibilidade
do app e identidade da release publicada; verificar os artefatos pelos hashes e
assinatura do manifesto. Sem base instalada, usar snapshot completo. A ausência
do pacote não cria um catálogo vazio nem aciona seeds ou fontes internas.

Manter referências privadas por tipo/ID e os overrides privados existentes. Não
alterar o schema privado, recalcular fatos clínicos ou converter bases. Resolver
qualquer divergência de IDs segundo a decisão da fase 02 antes de integrar.

## 3. Teste

Construir o app sem acervo nem servidor disponível e conferir que o executável
não inclui SQLite, JSON editorial ou mídias do catálogo. Instalar em perfil novo
e iniciar sem rede: mostrar o estado de conteúdo ausente e permitir o uso das
funções independentes dele, sem criar um banco público substituto.

Disponibilizar Rails, selecionar o idioma e obter a release compatível pela API.
Validar a primeira instalação completa, consultar entidades/relações, renderizar
texto e mídia e criar uma referência clínica. Desligar o servidor e reiniciar o
app, comprovando o uso offline do conteúdo instalado. Cobrir idioma indisponível,
release incompatível, pacote corrompido, falta de espaço, perda de rede e reinício
durante download/verificação/ativação, sem tratar arquivos parciais como instalados.
Verificar consultas reais e renderização, não apenas o instalador isolado.
Garantir que a atualização do catálogo não escreve nos bancos privados e que a
conexão pública recusa escrita.

## 4. Implementação Mínima

Adaptar `packages/engine/src/storage`, criar `engine/knowledge` e ajustar tipos,
queries, serviços e componentes atuais. Remover seeds públicos, imports de JSON
editorial, geração do banco público e caminhos de `system_media` sem função no
novo contrato. Preservar mídia privada e configurações do usuário. Não introduzir
fallback, leitura dupla ou feature flag para o modelo substituído.

Implementar descoberta, seleção, download e instalação inicial pela API do hub,
com estados de ausência e erro nos consumidores. A build do app não lê a pasta
do acervo, não incorpora releases e não inicia jobs do servidor.

## 5. Quality Gate

Na raiz do repositório:

```sh
cargo test -p vet-engine --test knowledge_installation
pnpm --filter vet-app test:run knowledge-consumption
```

Criar esses testes com servidor real temporário, pacote produzido pelo worker e
queries do app. Registrar a prova do executável empacotado sem catálogo, da
primeira obtenção pela API e do uso offline após instalar o conteúdo. Completar
os gates comuns e a skill, inclusive build do aplicativo sem depender do hub.
Próxima fase: 09.
