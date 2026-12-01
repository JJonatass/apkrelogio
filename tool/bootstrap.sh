#!/usr/bin/env bash
# Gera os arquivos de plataforma que o Flutter cria sozinho e aplica a configuração do CuidaTech.
# Rode uma vez depois de baixar o projeto (precisa do Flutter no PATH). É seguro rodar de novo.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f android/gradlew ]; then
  flutter create --platforms=android --project-name cuidatech --org br.com.cuidatech .
fi
rm -f test/widget_test.dart

APP=android/app/build.gradle.kts
[ -f "$APP" ] || { echo "Este Flutter gerou Gradle em Groovy; use Flutter 3.29 ou mais novo." >&2; exit 1; }
cp tool/templates/app.build.gradle.kts "$APP"

# A Activity do celular fica no flavor "phone"; a do relógio está em src/watch (mesmo pacote e nome).
rm -rf android/app/src/main/kotlin
mkdir -p android/app/src/phone/kotlin/br/com/cuidatech
cat > android/app/src/phone/kotlin/br/com/cuidatech/MainActivity.kt <<'KT'
package br.com.cuidatech

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity()
KT
# Nome do app (por flavor, definido no Gradle) e ícone próprio
sed -i 's/android:label="[^"]*"/android:label="@string\/app_name"/' android/app/src/main/AndroidManifest.xml
for d in mdpi hdpi xhdpi xxhdpi xxxhdpi; do
  mkdir -p "android/app/src/main/res/mipmap-$d"
  cp "tool/icon/ic_launcher_$d.png" "android/app/src/main/res/mipmap-$d/ic_launcher.png"
done

echo "Pronto. Celular: flutter run --flavor phone | Relógio: flutter run --flavor watch -t lib/main_watch.dart"
