# ADR 001 — Releases Independentes

Status: decisão de fronteira; implementação pendente.

O executável usa o updater oficial Tauri e seu contrato de assinatura. Conhecimento
usa SQLite, objetos de mídia e o manifest do pipeline próprio. A versão de um não
determina a versão do outro; compatibilidade é declarada no contrato do consumidor.

O código e os comandos de build do `vet-app` ficam neste repositório. Em uma
iniciativa futura, GitHub Actions executa esses comandos e publica os artefatos
no Cloudflare R2, de onde o site oferece os downloads. A execução da CI no GitHub
não implica usar GitHub Releases como destino de download.

O produtor Python/DuckDB nos dados gera pacotes; o hub Rails recebe e
distribui esses conteúdos adicionais para os apps. Não gera, registra ou publica executáveis. A escolha de armazenamento
para seus conteúdos é independente do R2 definido para os executáveis.

Essa separação permite corrigir conteúdo sem empacotar o aplicativo. Cada fluxo
publica somente os artefatos produzidos pelos comandos responsáveis.

Não compartilhar chaves privadas, payloads ou regras de instalação entre os
dois ciclos por conveniência. Plataformas, bucket e domínio de download serão
registrados antes da implementação correspondente. Nenhuma CI ou infraestrutura
é criada pelo planejamento atual.
