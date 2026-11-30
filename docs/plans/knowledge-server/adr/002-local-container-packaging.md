# ADR 002 — Imagem Do Hub E Ensaio Local Antes Da VPS

Status: decisão de arquitetura para implementação; empacotamento não iniciado.

## Decisão

Manter o código no monorepo e empacotar `apps/hub-server` como uma imagem Docker
independente, incluindo Rails, contratos, pipeline Python/DuckDB e dependências.
API e worker executam essa imagem em containers distintos no mesmo host.

Versionar o Dockerfile, as exclusões do build e a configuração Kamal no hub.
O Dockerfile define a imagem; Kamal coordena sua construção e implantação.
O [builder](https://kamal-deploy.org/docs/configuration/builders/) permite
definir contexto e Dockerfile; os
[papéis](https://kamal-deploy.org/docs/configuration/roles/) definem web e worker.

A [fase 10](../10-deployment.md) constrói e ensaia a imagem localmente. O comando
[Kamal build dev](https://kamal-deploy.org/docs/commands/build/) gera a imagem no
armazenamento local do Docker. Usar o alvo de produção, testar containers reais
e conferir seus parâmetros contra a configuração Kamal resolvida. A conclusão
não depende de VPS, domínio público, registry remoto ou CI hospedada.

O acervo sincronizado é montado como somente leitura. Bancos operacionais e fila,
revisões capturadas e artefatos usam armazenamento persistente fora dos containers;
segredos são fornecidos em execução. Essas raízes são configuráveis. Docker
documenta [bind mounts](https://docs.docker.com/engine/storage/bind-mounts/) e
[volumes](https://docs.docker.com/engine/storage/volumes/) para esses acessos.

## Motivo E Consequências

A VPS será contratada posteriormente. O empacotamento precisa ser verificável
na máquina do autor, com as mesmas dependências e o mesmo fluxo operacional
previstos para o servidor. Atualizar a imagem e atualizar o acervo são operações
independentes; recriar os containers preserva os dados persistentes.

Na implantação futura, Kamal entrega a imagem por um registry e a VPS a executa;
o runtime não requer o restante do monorepo. Versões, origem do código, arquitetura
e identidade da imagem fazem parte da evidência de cada build. A arquitetura da
VPS precisa corresponder à imagem validada; outra arquitetura exige novo ensaio.

## Fronteiras

Configuração/build Kamal e execução local não comprovam deploy remoto via SSH,
registry ou HTTPS público. Essa implantação depende de destino e solicitação
específicos e recebe seus próprios testes. A imagem do hub não inclui acervo,
bancos persistentes, segredos ou os executáveis do `vet-app`. A CI futura do app
permanece no fluxo GitHub Actions → R2 → site.
