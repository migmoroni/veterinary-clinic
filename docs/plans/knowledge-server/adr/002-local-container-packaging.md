# ADR 002 — Duas Imagens E Ensaio Local Antes Da VPS

Status: adotada; empacotamento pendente em P07/H07.

## Decisão

Empacotar produtor Python/DuckDB no repositório dos dados e hub Rails no monorepo.
Cada componente tem imagem independente. O produtor executa tarefa finita; web
e worker usam a imagem Rails em containers separados. Duas imagens podem ocupar
três containers enquanto houver geração. A mesma máquina/VPS pode executar todos.

Acervo, workspace/outbox e estado do hub são externos às imagens. Fonte é
somente leitura no produtor; inbox é somente leitura no hub. Cada componente
escreve somente seu estado, e os arquivos registrados pelo hub são independentes
da retenção do produtor. Segredos entram em execução.

Kamal define build/deploy da imagem Rails; o gerador é uma tarefa Docker própria.
Não depender de API do produtor, Docker socket no Rails ou um scheduler adicional.
Os [papéis Kamal](https://kamal-deploy.org/docs/configuration/roles/)
definem web/worker; o [builder](https://kamal-deploy.org/docs/configuration/builders/)
fecha contexto/Dockerfile. Armazenamento segue [volumes](https://docs.docker.com/engine/storage/volumes/)
e [bind mounts](https://docs.docker.com/engine/storage/bind-mounts/).

## Motivo E Consequências

O produtor tem dependências, versões e limites próprios. Conteúdo é atualizado
pela entrega dos pacotes. A operação local prova as mesmas imagens/mounts do
cenário previsto para uma VPS, sem exigir contratação ou publicação externa.
Manter duas imagens tem custo explícito de build e identificação dos artefatos.

[P07](../../../../../veterinary-clinic-data/docs/plans/knowledge-producer/07-container-and-delivery.md)
prova o produtor isolado; [H07](../07-deployment.md) prova o fluxo conjunto.
Kamal build local e containers não comprovam SSH, registry ou HTTPS remoto.
Esses itens recebem destino e aceite quando solicitados. A CI do executável
permanece GitHub Actions → R2 → site, independente dos conteúdos.
