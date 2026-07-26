#!/usr/bin/env bash
# setup-android-signing.sh — liga app/android/app/build.gradle.kts a um
# keystore de release lido de app/keystore.properties (SPEC.md §15/§18).
#
# Por quê isso é um script e não edição manual do build.gradle.kts: como
# app/android não é versionado (scripts/bootstrap-platforms.sh regenera do
# zero), qualquer edição direta nesse arquivo se perde na próxima
# regeneração — este script reaplica a configuração de assinatura, o mesmo
# tratamento de scripts/apply-disguise-branding.sh.
#
# A chave de assinatura em si (app/keystore.properties + o .jks) fica FORA
# de app/android/, então sobrevive à regeneração da scaffolding — nunca é
# a mesma chave usada para cifra/identidade Nostr do usuário (chaves
# separadas por propósito, ver knowledge/concepts/security.md).
#
# Sem app/keystore.properties: build.gradle.kts cai para a assinatura de
# debug (mesmo comportamento padrão do `flutter create`) — `flutter run
# --release` continua funcionando em dev sem keystore configurado.
#
# Idempotente: seguro rodar de novo a qualquer momento.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/app" 2>/dev/null || { echo "diretório app/ não encontrado — pulando"; exit 0; }

gradle_file="android/app/build.gradle.kts"
if [ ! -f "$gradle_file" ]; then
  echo "aviso: $gradle_file não existe — rode scripts/bootstrap-platforms.sh primeiro"
  exit 0
fi

marker="// setup-android-signing.sh"
if grep -qF "$marker" "$gradle_file"; then
  echo "$gradle_file já tem a configuração de assinatura — nada a fazer."
  exit 0
fi

if [ ! -f "keystore.properties" ]; then
  echo "aviso: app/keystore.properties não existe ainda — copie de"
  echo "  app/keystore.properties.example e preencha com o keystore real"
  echo "  antes de gerar um build de release assinado de verdade."
  echo "Aplicando mesmo assim: sem esse arquivo, o build cai para a chave de debug."
fi

header_file="$(mktemp)"
signing_configs_file="$(mktemp)"
trap 'rm -f "$header_file" "$signing_configs_file"' EXIT

cat > "$header_file" <<EOF
$marker
import java.util.Properties
import java.io.FileInputStream

val keystorePropertiesFile = rootProject.file("../keystore.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

EOF
cat "$gradle_file" >> "$header_file"
mv "$header_file" "$gradle_file"

cat > "$signing_configs_file" <<'EOF'
    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = keystoreProperties["storeFile"]?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }
EOF
sed -i "/^android {\$/r $signing_configs_file" "$gradle_file"

release_signing_file="$(mktemp)"
trap 'rm -f "$release_signing_file"' EXIT
cat > "$release_signing_file" <<'EOF'
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
EOF
sed -i -e '/signingConfig = signingConfigs\.getByName("debug")/{' \
       -e "r $release_signing_file" \
       -e 'd' \
       -e '}' \
       "$gradle_file"
rm -f "$release_signing_file" "$signing_configs_file"

echo "alterado: $gradle_file (signingConfig de release lendo app/keystore.properties)"
