#!/usr/bin/env bash
# setup-android-backup.sh — desliga o backup do Android (adb backup, backup
# na nuvem e transferência entre aparelhos) no app/android gerado.
#
# Sem isso, allowBackup fica no padrão (true) e os bancos SQLCipher, o banco
# oculto e os arquivos-canário podem ser extraídos via adb — e só a existência
# deles já revela o vault oculto.
#
# Reaplique depois de qualquer scripts/bootstrap-platforms.sh do zero.
# Idempotente: seguro rodar de novo a qualquer momento.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/app" 2>/dev/null || { echo "diretório app/ não encontrado — pulando"; exit 0; }

manifest="android/app/src/main/AndroidManifest.xml"
if [ ! -f "$manifest" ]; then
  echo "aviso: $manifest não existe — rode scripts/bootstrap-platforms.sh primeiro"
  exit 0
fi

rules_dir="android/app/src/main/res/xml"
mkdir -p "$rules_dir"
cat > "$rules_dir/data_extraction_rules.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<!-- Gerado por scripts/setup-android-backup.sh: nada sai do aparelho. -->
<data-extraction-rules>
    <cloud-backup>
        <exclude domain="root" path="." />
        <exclude domain="file" path="." />
        <exclude domain="database" path="." />
        <exclude domain="sharedpref" path="." />
        <exclude domain="external" path="." />
    </cloud-backup>
    <device-transfer>
        <exclude domain="root" path="." />
        <exclude domain="file" path="." />
        <exclude domain="database" path="." />
        <exclude domain="sharedpref" path="." />
        <exclude domain="external" path="." />
    </device-transfer>
</data-extraction-rules>
EOF

if grep -q 'android:allowBackup' "$manifest"; then
  sed -i 's/android:allowBackup="[^"]*"/android:allowBackup="false"/' "$manifest"
else
  sed -i '0,/<application/s//<application\n        android:allowBackup="false"\n        android:fullBackupContent="false"\n        android:dataExtractionRules="@xml\/data_extraction_rules"/' "$manifest"
fi

echo "alterado: $manifest (backup desligado) + $rules_dir/data_extraction_rules.xml"
