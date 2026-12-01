# -----------------------------------------------------------------------------
# MODULE: php-live
# Description: PHP dev server with automatic browser reload. Serves a docroot
#              through PHP's built-in server and injects a small polling client
#              (php-live-router.php), so an open tab refreshes on any edit.
#              No extra packages beyond php/curl, already on the system.
#
# Usage:  cd <php-project> && php-live [-o] [-p PORT] [DOCROOT]
# -----------------------------------------------------------------------------
{ pkgs, ... }:

let
  # The router PHP runs for every request; injected, so it lives beside this
  # module and is copied into the store as a fixed path.
  router = ./php-live-router.php;
in
{
  home.packages = [
    (pkgs.writeShellApplication {
      name = "php-live";
      runtimeInputs = [ pkgs.php pkgs.curl pkgs.coreutils ];
      text = ''
        usage() {
          cat <<'EOF'
        php-live - live-reloading PHP dev server (no extra packages)

        Usage:
          php-live [options] [DOCROOT]

        Serves DOCROOT (default: ./src if it exists, else the current directory)
        with PHP's built-in server and injects a reload client, so an open browser
        tab refreshes itself whenever a file under DOCROOT changes.

        Options:
          -p, --port PORT   Port to listen on (default 8080, or $PHP_LIVE_PORT)
          -o, --open        Open the page in your browser once it is up
          -h, --help        Show this help

        Examples:
          cd ~/my-php-project && php-live            # serves ./src on :8080
          php-live -o public                         # serves ./public and opens it
          php-live -p 9000 .                         # serves the current dir on :9000
        EOF
        }

        PORT="''${PHP_LIVE_PORT:-8080}"
        OPEN=0
        ROOT=""
        ROUTER="''${PHP_LIVE_ROUTER:-${router}}"

        while (( $# )); do
          case "$1" in
            -p|--port) PORT="''${2:?php-live: --port needs a value}"; shift 2 ;;
            -o|--open) OPEN=1; shift ;;
            -h|--help) usage; exit 0 ;;
            --) shift; break ;;
            -*) echo "php-live: unknown option: $1" >&2; usage >&2; exit 2 ;;
            *) ROOT="$1"; shift ;;
          esac
        done

        if [[ ! -f $ROUTER ]]; then
          echo "php-live: router not found: $ROUTER" >&2
          exit 1
        fi

        # Default docroot: ./src when present (the common layout), else the cwd.
        if [[ -z $ROOT ]]; then
          if [[ -d ./src ]]; then ROOT=./src; else ROOT=.; fi
        fi
        if [[ ! -d $ROOT ]]; then
          echo "php-live: not a directory: $ROOT" >&2
          exit 1
        fi
        ROOT="$(cd "$ROOT" && pwd)"

        export PHP_LIVE_ROOT="$ROOT"
        # A few workers so the reload poll never blocks a real request.
        export PHP_CLI_SERVER_WORKERS="''${PHP_CLI_SERVER_WORKERS:-4}"

        URL="http://127.0.0.1:''${PORT}/"
        echo "php-live: serving $ROOT"
        echo "php-live: ''${URL}  (Ctrl-C to stop)"

        if (( OPEN )); then
          (
            for _ in $(seq 1 50); do
              curl -fsS -o /dev/null "$URL" 2>/dev/null && break
              sleep 0.1
            done
            if command -v omarchy-launch-browser >/dev/null 2>&1; then
              omarchy-launch-browser "$URL"
            else
              xdg-open "$URL" >/dev/null 2>&1 || true
            fi
          ) &
        fi

        exec php -d display_errors=1 -d error_reporting=E_ALL \
          -S "127.0.0.1:''${PORT}" -t "$ROOT" "$ROUTER"
      '';
    })
  ];
}
