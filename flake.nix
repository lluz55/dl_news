{
  description = ''
    Template multiplataforma (Android/Linux/Web) offline-first com sync via
    Nostr. Ambiente de desenvolvimento canônico: NixOS/Nix com flakes
    (ver SPEC.md §13.1). Android SDK/NDK vêm do flake input
    github:tadfisher/android-nixpkgs (ver SPEC.md §13.2) — nunca de
    androidenv "cru" ou instalação manual.
  '';

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";

    # Android SDK/NDK reprodutível via flake input do GitHub (SPEC §13.2).
    android-nixpkgs = {
      url = "github:tadfisher/android-nixpkgs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, flake-utils, android-nixpkgs, ... }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true; # necessário para o Android SDK
        };

        # Versões pinadas explicitamente — nunca "latest" implícito
        # (SPEC §13.2). Atualize com:
        #   nix flake lock --update-input android-nixpkgs
        # e faça o bump das versões abaixo deliberadamente.
        androidSdk = android-nixpkgs.sdk.${system} (sdkPkgs: with sdkPkgs; [
          cmdline-tools-latest
          build-tools-35-0-0
          build-tools-36-0-0
          platform-tools
          platforms-android-34
          platforms-android-35
          platforms-android-36
          # API 37: exigida pelo receive_sharing_intent 1.9 (share target), 2026-12-10.
          platforms-android-37-0
          cmake-3-22-1
          ndk-28-2-13676358
          emulator
        ]);

        # Deps de sistema para Flutter Linux desktop (GTK) + libsecret
        # (flutter_secure_storage no Linux usa libsecret/keyring). Cifra em
        # repouso do store local (SQLCipher, SPEC §6/§10.5) NÃO depende de
        # um pacote Nix aqui: o build hook do `package:sqlite3` baixa o
        # binário SQLCipher precompilado sozinho (ver app/pubspec.yaml
        # `hooks.user_defines.sqlite3`).
        linuxAppDeps = with pkgs; [
          gtk3
          glib
          pkg-config
          clang
          cmake
          ninja
          libsecret
          jsoncpp
          # Áudio no Linux (just_audio_media_kit → libmpv), aprovado 2026-12-10.
          mpv-unwrapped
        ];

        goDeps = with pkgs; [ go protobuf protoc-gen-go ];

        # go vet/test já cobrem correção; govulncheck audita CVEs conhecidas
        # nas dependências fixadas em go.sum (scripts/check-go.sh, SPEC §10.4).
        goSecurityDeps = [ pkgs.govulncheck ];
      in
      {
        devShells = {
          default = self.devShells.${system}.app-linux;

          # Flutter + deps de build do Linux (GTK, pkg-config, clang, cmake, ninja)
          app-linux = pkgs.mkShell {
            buildInputs = [ pkgs.flutter ] ++ linuxAppDeps;
            shellHook = ''
              echo "devShell app-linux: flutter $(flutter --version | head -n1)"

              # O binário do SQLCipher baixado pelo hook do package:sqlite3
              # (app/pubspec.yaml `hooks.user_defines.sqlite3`) é copiado para
              # app/build/linux/x64/<mode>/bundle/lib/libsqlcipher.so, e o
              # executável principal já resolve isso via RUNPATH $ORIGIN/lib.
              # Mas o dlopen('libsqlcipher.so') do FFI (package:sqlite3) roda
              # de dentro de libflutter_linux_gtk.so — cujo RUNPATH (vindo do
              # Flutter engine da Nix) não inclui $ORIGIN/lib — e o NixOS não
              # tem /usr/lib nem cache do ldconfig para achar a lib por outro
              # caminho. Sem isto, "PRAGMA key" falha com "libsqlcipher.so:
              # cannot open shared object file" (ver
              # app/lib/data/local/ciphered_sqlite_crdt.dart).
              #
              # $PWD nem sempre é a raiz do flake (ex.: `nix develop` rodado
              # de dentro de app/, que é o caso comum já que é lá que se roda
              # `flutter run`) — por isso sobe os diretórios até achar o
              # flake.nix, igual o próprio Nix faz ("searching up") antes de
              # montar os caminhos do bundle relativos a essa raiz.
              _flake_root="$PWD"
              while [ "$_flake_root" != "/" ] && [ ! -f "$_flake_root/flake.nix" ]; do
                _flake_root="$(dirname "$_flake_root")"
              done
              if [ -f "$_flake_root/flake.nix" ]; then
                export LD_LIBRARY_PATH="$_flake_root/app/build/linux/x64/debug/bundle/lib:$_flake_root/app/build/linux/x64/profile/bundle/lib:$_flake_root/app/build/linux/x64/release/bundle/lib:${pkgs.lib.makeLibraryPath [ pkgs.mpv-unwrapped ]}:$LD_LIBRARY_PATH"
              else
                echo "aviso: não achei flake.nix subindo a partir de $PWD; LD_LIBRARY_PATH do bundle do SQLCipher não foi ajustado" >&2
              fi
              unset _flake_root
            '';
          };

          # Android SDK/NDK via github:tadfisher/android-nixpkgs (SPEC §13.2).
          # jdk17 é obrigatório aqui: o Gradle do app (sourceCompatibility/
          # targetCompatibility = VERSION_17 em android/app/build.gradle.kts)
          # não builda sem JAVA_HOME — sem isso, `flutter build apk` falha
          # com "JAVA_HOME is not set" antes mesmo de chegar no seu código.
          android = pkgs.mkShell {
            buildInputs = [ pkgs.flutter pkgs.jdk17 androidSdk pkgs.patchelf ] ++ linuxAppDeps;
            ANDROID_HOME = "${androidSdk}/share/android-sdk";
            ANDROID_SDK_ROOT = "${androidSdk}/share/android-sdk";
            JAVA_HOME = "${pkgs.jdk17}";
            shellHook = ''
              echo "devShell android: ANDROID_HOME=$ANDROID_HOME, JAVA_HOME=$JAVA_HOME"

              # Gradle composite build workaround:
              # includeBuild() em settings.gradle.kts aponta para
              # $flutterSdk/packages/flutter_tools/gradle, que no Nix
              # store é read-only. O Gradle precisa gravar nesse diretório.
              # Copiamos (resolvendo symlinks) o plugin dir para um cache
              # gravável e apontamos flutter.sdk em local.properties para lá.
              _flake_root="$PWD"
              while [ "$_flake_root" != "/" ] && [ ! -f "$_flake_root/flake.nix" ]; do
                _flake_root="$(dirname "$_flake_root")"
              done
              _CACHE="$HOME/.cache/dl_news/flutter-sdk-gradle"
              _PROPS="$_flake_root/app/android/local.properties"
              _STAMP="$_CACHE/.nix-store-path"
              # Determina o SDK original (Nix store)
              _ORIG_SDK=""
              if [ -f "$_PROPS" ]; then
                _CUR_SDK=$(grep '^flutter\.sdk=' "$_PROPS" | cut -d= -f2)
                if echo "$_CUR_SDK" | grep -q '^/nix/store/'; then
                  _ORIG_SDK="$_CUR_SDK"
                elif [ -f "$_STAMP" ]; then
                  _ORIG_SDK=$(cat "$_STAMP")
                fi
                unset _CUR_SDK
              fi
              if [ -z "$_ORIG_SDK" ] && command -v flutter >/dev/null 2>&1; then
                _ORIG_SDK=$(dirname "$(dirname "$(readlink -f "$(command -v flutter)")")")
              fi
              if [ -n "$_ORIG_SDK" ] && echo "$_ORIG_SDK" | grep -q '^/nix/store/'; then
                _GRADLE_DIR="$_ORIG_SDK/packages/flutter_tools/gradle"
                if [ ! -w "$_GRADLE_DIR" ] || [ ! -d "$_GRADLE_DIR" ]; then
                  _NEEDS_REBUILD=0
                  if [ ! -d "$_CACHE" ] || [ ! -f "$_STAMP" ]; then
                    _NEEDS_REBUILD=1
                  elif [ "$(cat "$_STAMP" 2>/dev/null)" != "$_ORIG_SDK" ]; then
                    _NEEDS_REBUILD=1
                    echo "  flutter SDK mudou, recriando shadow" >&2
                  fi
                  if [ "$_NEEDS_REBUILD" = 1 ]; then
                    echo "  criando shadow gravável do plugin gradle em $_CACHE" >&2
                    chmod -R +w "$_CACHE" 2>/dev/null || true
                    rm -rf "$_CACHE"
                    mkdir -p "$_CACHE/packages/flutter_tools"
                    cp -rL "$_ORIG_SDK/packages/flutter_tools/gradle" \
                          "$_CACHE/packages/flutter_tools/"
                    chmod -R +w "$_CACHE/packages/flutter_tools/gradle"
                    # bin/cache também precisa ser gravável: o Nix store não
                    # vem com bin/cache/artifacts pré-populado (só dart-sdk,
                    # flutter_tools.snapshot etc.), e o Flutter baixa ali os
                    # engine artifacts do Android sob demanda (ex.:
                    # android-arm64-release) — sem isto, falha com
                    # "FileSystemException ... bin/cache/artifacts ...
                    # Read-only file system".
                    mkdir -p "$_CACHE/bin/cache"
                    for _entry in "$_ORIG_SDK/bin/cache"/*; do
                      _base=$(basename "$_entry")
                      if [ ! -e "$_CACHE/bin/cache/$_base" ]; then
                        ln -s "$_entry" "$_CACHE/bin/cache/$_base"
                      fi
                    done
                    for _entry in "$_ORIG_SDK/bin"/*; do
                      _base=$(basename "$_entry")
                      if [ "$_base" != "cache" ] && [ ! -e "$_CACHE/bin/$_base" ]; then
                        ln -s "$_entry" "$_CACHE/bin/$_base"
                      fi
                    done
                    for _entry in "$_ORIG_SDK"/*; do
                      _base=$(basename "$_entry")
                      if [ "$_base" != "packages" ] && [ "$_base" != "bin" ] && [ ! -e "$_CACHE/$_base" ]; then
                        ln -s "$_entry" "$_CACHE/$_base"
                      fi
                    done
                    for _entry in "$_ORIG_SDK/packages"/*; do
                      _base=$(basename "$_entry")
                      if [ "$_base" != "flutter_tools" ] && [ ! -e "$_CACHE/packages/$_base" ]; then
                        ln -s "$_entry" "$_CACHE/packages/$_base"
                      fi
                    done
                    echo "$_ORIG_SDK" > "$_STAMP"
                  fi
                  export FLUTTER_ROOT="$_CACHE"
                  echo "  FLUTTER_ROOT=$FLUTTER_ROOT" >&2
                  unset _GRADLE_DIR _NEEDS_REBUILD _entry _base

                  # `flutter precache`/build baixam sob demanda, para dentro
                  # de bin/cache/artifacts (agora gravável), binários ELF
                  # genéricos linkados contra o glibc "de sistema" (ex.:
                  # engine/linux-x64/impellerc, o compilador de shaders do
                  # Impeller — usado mesmo em builds Android). Esses binários
                  # não rodam no NixOS sem interpretador/RPATH corrigidos
                  # (ver https://nix.dev/permalink/stub-ld), e falham com
                  # "Could not start dynamically linked executable". Como o
                  # download é sob demanda (não dá para prever o que vai
                  # aparecer), corrigimos qualquer coisa nova a cada entrada
                  # no shell — arquivos já corretos (symlinks do Nix store,
                  # ou já corrigidos antes) são pulados via o prefixo
                  # /nix/store no interpretador atual.
                  if [ -d "$_CACHE/bin/cache/artifacts" ] && command -v patchelf >/dev/null 2>&1; then
                    _NIX_LD=$(patchelf --print-interpreter "$(readlink -f "$(command -v dart)")" 2>/dev/null || true)
                    if [ -n "$_NIX_LD" ]; then
                      _NIX_LD_LIB=$(dirname "$_NIX_LD")
                      find "$_CACHE/bin/cache/artifacts" -type f 2>/dev/null | while IFS= read -r _bin; do
                        _cur_interp=$(patchelf --print-interpreter "$_bin" 2>/dev/null) || continue
                        case "$_cur_interp" in
                          /nix/store/*) ;;
                          *)
                            chmod +w "$_bin"
                            patchelf --set-interpreter "$_NIX_LD" --set-rpath "$_NIX_LD_LIB" "$_bin" 2>/dev/null \
                              && echo "  corrigido p/ NixOS (interp/rpath): ''${_bin#"$_CACHE"/}" >&2
                            ;;
                        esac
                      done
                    fi
                    unset _NIX_LD _NIX_LD_LIB
                  fi
                fi
              fi
              # Writable Android SDK overlay:
              # sdkmanager/Gradle tenta instalar componentes (platforms,
              # build-tools) sob ANDROID_HOME, que no Nix store é read-only.
              # Criamos um overlay: cada dir de categoria (platforms/,
              # build-tools/, ndk/) é real e gravável; os componentes
              # existentes são symlinks pro Nix store.
              if [ -n "$ANDROID_HOME" ] && echo "$ANDROID_HOME" | grep -q '^/nix/store/'; then
                _A_CACHE="$HOME/.cache/dl_news/android-sdk"
                _A_STAMP="$_A_CACHE/.nix-sdk-path"
                if [ ! -d "$_A_CACHE" ] || [ ! -f "$_A_STAMP" ] || \
                   [ "$(cat "$_A_STAMP" 2>/dev/null)" != "$ANDROID_HOME" ]; then
                  echo "  criando shadow gravável do Android SDK em $_A_CACHE" >&2
                  chmod -R +w "$_A_CACHE" 2>/dev/null || true
                  rm -rf "$_A_CACHE"
                  mkdir -p "$_A_CACHE"
                  for _entry in "$ANDROID_HOME"/*; do
                    _base=$(basename "$_entry")
                    if [ -d "$_entry" ]; then
                      mkdir -p "$_A_CACHE/$_base"
                      chmod +w "$_A_CACHE/$_base"
                      for _sub in "$_entry"/*; do
                        [ -e "$_sub" ] || continue
                        _subbase=$(basename "$_sub")
                        [ ! -e "$_A_CACHE/$_base/$_subbase" ] || continue
                        ln -s "$_sub" "$_A_CACHE/$_base/$_subbase"
                      done
                    else
                      [ ! -e "$_A_CACHE/$_base" ] || continue
                      ln -s "$_entry" "$_A_CACHE/$_base"
                    fi
                  done
                  echo "$ANDROID_HOME" > "$_A_STAMP"
                fi
                export ANDROID_HOME="$_A_CACHE"
                export ANDROID_SDK_ROOT="$_A_CACHE"
                echo "  ANDROID_HOME=$_A_CACHE" >&2
                unset _A_CACHE _A_STAMP _entry _base _sub _subbase
              fi
              unset _CACHE _PROPS _STAMP _ORIG_SDK _flake_root
            '';
          };

          # Go para a CLI + protobuf (codegen compartilhado com o app Dart)
          cli = pkgs.mkShell {
            buildInputs = goDeps ++ goSecurityDeps;
            shellHook = ''
              echo "devShell cli: $(go version)"
            '';
          };

          # Ferramentas de segurança/qualidade que não pertencem a um único
          # alvo (app/cli): scripts/check-secrets.sh (gitleaks),
          # scripts/sign-release.sh (minisign, SPEC.md §15/§18). Deliberadamente
          # sem Flutter/Go — só o suficiente para varrer/assinar rápido no CI.
          tools = pkgs.mkShell {
            buildInputs = [ pkgs.gitleaks pkgs.minisign ];
            shellHook = ''
              echo "devShell tools: gitleaks $(gitleaks version), $(minisign -v)"
            '';
          };
        };

        packages = {
          # Binário da CLI Go. vendorHash é placeholder — depois de
          # `cd cli && go mod tidy`, rode `nix build .#cli` e cole o hash
          # real reportado pelo erro de mismatch.
          cli = pkgs.buildGoModule {
            pname = "dl-news-cli";
            version = "0.1.0";
            src = ./cli;
            vendorHash = "sha256-sGk1jI+4/fZw7eSrR7fNJgwsHffhVbwwx53Hb8XAOj4=";
            env.CGO_ENABLED = "0";
            ldflags = [ "-s" "-w" ];
          };

          # Build Linux/Web do app Flutter: não são triviais de expressar como
          # derivação Nix pura (toolchain do Flutter não é hermética como o Go).
          # Padrão do template (SPEC §13.2, "Honestidade sobre Android"): builds
          # rodam via `flutter build ...` dentro do devShell correspondente,
          # não como `nix build`. Ver README.md "Início rápido".
        };

        formatter = pkgs.nixpkgs-fmt;
      });
}
