# Fase 02 — CI No GitHub E Downloads Pelo R2

Plano futuro. Dependência: updater local aprovado. Os builds do `vet-app` são
executados pela CI do GitHub Actions neste repositório e publicados no Cloudflare
R2 para download pelo site. A implantação depende da definição do bucket, domínio,
credenciais e autorização de publicação; não integra o trabalho atual do hub.

## Invariantes E Contexto

Ler [README](README.md), contrato do updater e comandos de build já validados.
Esta fase distribui executáveis. O [hub Rails](../../knowledge-server/README.md)
oferta conteúdos adicionais por sua API, jobs e contratos de release. Não participa da
CI do executável nem é uma dependência do site para oferecer esses downloads.

## 1. Especificação

Definir matriz de plataformas, tags, canal e origem pública. Fixar a toolchain do
CI a partir dos manifests/lockfiles do workspace. Definir bucket e origem HTTP de
download no R2, além dos links por plataforma no site. Preparar workflow e
payloads revisáveis antes de pedir credenciais ou publicar.

## 2. Contrato/Schema

Definir identidade imutável de cada artefato, tamanho, checksum, assinatura e
manifest do updater. O ponteiro de canal só muda depois de todos os artefatos
necessários estarem disponíveis no R2 e verificados pela origem de download.
O site apresenta links para esses mesmos artefatos, com plataforma e versão
corretas. Não criar uma segunda cópia de distribuição no hub ou no GitHub Releases.

## 3. Teste

Cobrir plataforma incompleta, bytes divergentes, retry idempotente, falha antes
da promoção e recusa de sobrescrever artefato publicado. Testar o workflow com
destino local controlado e consumir o manifest pelo updater. Validar que os links
do site resolvem os arquivos e versões publicados, sem depender do hub Rails.

## 4. Implementação Mínima

Criar o workflow em `.github/workflows/`, usando os comandos de build do `vet-app`
deste repositório, assinatura, upload ao R2 e promoção. Integrar os downloads ao
site. Chaves de produção e credenciais de publicação usam secrets protegidos.
Não exigir registro em API Rails nem criar replicação entre providers.
CI chama os comandos existentes e não replica lógica
de versionamento ou empacotamento.

## 5. Quality Gate — Árbitro Cego

```sh
pnpm app-release:verify -- publish
git diff --check
```

Todos os testes de publicação e consumo local retornam 0. Executar depois
[$validate-workspace](../../../../.agents/skills/validate-workspace/SKILL.md) e atualizar
o state. Registrar implantação real separadamente; teste local não prova release
disponível no R2 ou acessível pelo site.
