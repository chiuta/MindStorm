# MINDSTORM

> Fala. Escreve. Ordena as ideias. Guarda as palavras.

[English](README.md) · [Română](README.ro.md) · [Français](README.fr.md) · [Italiano](README.it.md) · [Español](README.es.md) · **Português** · [Deutsch](README.de.md) · [Magyar](README.hu.md) · [Български](README.bg.md) · [Čeština](README.cs.md) · [Ελληνικά](README.el.md) · [Hrvatski](README.hr.md) · [Македонски](README.mk.md) · [Polski](README.pl.md) · [Русский](README.ru.md) · [Slovenčina](README.sk.md) · [Српски](README.sr.md) · [Українська](README.uk.md) · [Türkçe](README.tr.md) · [Shqip](README.sq.md) · [Հայերեն](README.hy.md) · [Esperanto](README.eo.md) · [Latina](README.la.md) · [Qırımtatarca](README.crh.md) · [Romani](README.rmy.md) · [Русиньскый](README.rue.md) · [ייִדיש](README.yi.md)

<div>

O MINDSTORM é uma aplicação Android/iOS privada para reuniões entre sócios: grava e transcreve no telemóvel, deixa ordenar cada ideia pelo que importa — importante, de princípio, de teste — e exporta um relatório limpo diretamente para a sua biblioteca CartaColibri.

**[Transferir o APK](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.apk)** · **[Transferir o IPA](https://github.com/chiuta/MindStorm/releases/latest/download/mindstorm.ipa)** · [Código-fonte](https://github.com/chiuta/MindStorm)

**[Guia de utilização](GUIDE.pt.md)** · **[▶ Tutorial em vídeo](docs/video/pt.mp4)**

## O que faz

- **Fala, ele escreve** — O reconhecimento de voz offline transforma a conversa em texto à medida que acontece, mesmo com o ecrã apagado.
- **As palavras são o registo** — O áudio fica no telemóvel: pode voltar a ouvir cada nota e verificar o que foi entendido; nas Definições pode escolher apagá-lo após a transcrição.
- **Ordene pelo que importa** — Marque ideias como importantes, de princípio ou de teste; etiquete decisões, ações, perguntas e riscos — ao toque ou por voz.
- **Quem disse o quê** — Adicione os participantes e toque em quem fala; veja as notas por interlocutor, por importância ou por tipo.
- **Direto para o CartaColibri** — Um relatório Markdown com etiquetas, mais o ficheiro de importação que o CartaColibri lê: as reuniões tornam-se documentos pesquisáveis e citáveis.
- **Privada e aberta** — Sem conta, sem nuvem, sem anúncios, sem rastreio. Licença MIT, escrita do zero.

## Como funciona

1. Crie uma sessão, adicione os participantes e confirme que sabem que a conversa é gravada.
2. Prima Gravar. Toque no nome de quem fala à medida que a conversa avança; marque o que importa.
3. Exporte o relatório: partilhe-o ou guarde-o numa pasta sincronizada com o CartaColibri.

## 27 idiomas

Toda a interface, esta página e a documentação existem em 27 idiomas. Transcrição offline, em direto (Vosk): English, Français, Italiano, Español, Português, Deutsch, Русский, Українська, Türkçe, Čeština, Polski, Esperanto. Quase em direto, após cada pausa (Whisper): Română, Magyar, Български, Hrvatski, Македонски, Slovenčina, Српски, Shqip, Հայերեն, Ελληνικά, Latina, ייִדיש. Aproximada, pelo idioma mais próximo: Qırımtatarca, Romani, Русиньскый. O reconhecimento de voz do telefone e as notas escritas funcionam em todos os idiomas.

## Privacidade

Tudo fica no telemóvel. O único uso da rede é a transferência opcional de um modelo de voz. Você escolhe quando exportar e para onde.

## Clean-room

O MINDSTORM foi escrito do zero a partir de descrições públicas de formatos e APIs. Não contém código, textos ou dados de outras aplicações de notas ou de gravação.

*As traduções fora dos oito idiomas principais (ro, en, fr, it, es, pt, de, hu) são automáticas e ainda não foram revistas por falantes nativos. Correções são bem-vindas.*

## Signing the Android APK

Release APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.

1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`
2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.
3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.

APKs previously signed with the old public key (now removed) must be uninstalled and installed again once.

---
Licença Apache-2.0 · Alexio · trom.tf

</div>
