# dbterm: keyboard-first terminal database workbench for PostgreSQL,
# MySQL/MariaDB, SQLite, Turso and Cloudflare D1.
#
# Not in nixpkgs, so built from source here. The module has a local
# `replace github.com/rivo/uniseg => ./internal/uniseg`, which `go mod
# vendor` resolves from the source tree, so nothing extra is needed for it.
{ lib
, buildGoModule
, fetchFromGitHub
}:

buildGoModule (finalAttrs: {
  pname = "dbterm";
  version = "0.11.2";

  src = fetchFromGitHub {
    owner = "shreyam1008";
    repo = "dbterm";
    rev = "5df5487ce3dec9ed03be59850131cb9d70aafec4";
    hash = "sha256-CepY93MshWfCEddibXxk1JMP2jKCNnzZEy/fiLmculE=";
  };

  vendorHash = "sha256-0BnmjYiZRC4ZOWrfxGhWysXLLOb20yTMlZM3flcT5qY=";

  # Only the CLI/TUI entrypoint; the repository also carries a website and
  # packaging material that are not part of the Go module.
  subPackages = [ "cmd/dbterm" ];

  # CGO off matches upstream's own release build (modernc.org/sqlite is pure
  # Go), and keeps the result a single static binary.
  env.CGO_ENABLED = 0;

  # dbterm hardcodes its Catppuccin Mocha palette in internal/ui/app.go, in
  # ~400 inline tview colour tags across the TUI, and in the raw ANSI truecolor
  # escape sequences the CLI banner and subcommands print. Omarchy's desktop is
  # Gruvbox, so retheme the binary to match. Purely cosmetic -- no control flow,
  # data or logic is touched.
  postPatch = ''
    substituteInPlace internal/ui/app.go \
      --replace-fail 'tcell.NewRGBColor(30, 30, 46)'    'tcell.NewRGBColor(40, 40, 40)' \
      --replace-fail 'tcell.NewRGBColor(24, 24, 37)'    'tcell.NewRGBColor(30, 30, 30)' \
      --replace-fail 'tcell.NewRGBColor(17, 17, 27)'    'tcell.NewRGBColor(22, 22, 22)' \
      --replace-fail 'tcell.NewRGBColor(49, 50, 68)'    'tcell.NewRGBColor(60, 56, 54)' \
      --replace-fail 'tcell.NewRGBColor(69, 71, 90)'    'tcell.NewRGBColor(80, 73, 69)' \
      --replace-fail 'tcell.NewRGBColor(205, 214, 244)' 'tcell.NewRGBColor(212, 190, 152)' \
      --replace-fail 'tcell.NewRGBColor(166, 173, 200)' 'tcell.NewRGBColor(189, 174, 147)' \
      --replace-fail 'tcell.NewRGBColor(108, 112, 134)' 'tcell.NewRGBColor(124, 111, 100)' \
      --replace-fail 'tcell.NewRGBColor(166, 227, 161)' 'tcell.NewRGBColor(169, 182, 101)' \
      --replace-fail 'tcell.NewRGBColor(243, 139, 168)' 'tcell.NewRGBColor(234, 105, 98)' \
      --replace-fail 'tcell.NewRGBColor(255, 180, 150)' 'tcell.NewRGBColor(225, 135, 92)' \
      --replace-fail 'tcell.NewRGBColor(137, 180, 250)' 'tcell.NewRGBColor(125, 174, 163)' \
      --replace-fail 'tcell.NewRGBColor(203, 166, 247)' 'tcell.NewRGBColor(211, 134, 155)' \
      --replace-fail 'tcell.NewRGBColor(249, 226, 175)' 'tcell.NewRGBColor(216, 166, 87)' \
      --replace-fail 'tcell.NewRGBColor(148, 226, 213)' 'tcell.NewRGBColor(137, 180, 130)' \
      --replace-fail 'tcell.NewRGBColor(32, 58, 43)'    'tcell.NewRGBColor(59, 61, 49)' \
      --replace-fail 'tcell.NewRGBColor(61, 55, 31)'    'tcell.NewRGBColor(66, 59, 47)' \
      --replace-fail 'tcell.NewRGBColor(91, 75, 31)'    'tcell.NewRGBColor(84, 72, 52)' \
      --replace-fail 'tcell.NewRGBColor(63, 34, 43)'    'tcell.NewRGBColor(69, 50, 49)'

    find internal cmd -name '*.go' -exec sed -i \
      -e 's/#a6adc8/#bdae93/g' \
      -e 's/#89b4fa/#7daea3/g' \
      -e 's/#6c7086/#7c6f64/g' \
      -e 's/#a6e3a1/#a9b665/g' \
      -e 's/#f9e2af/#d8a657/g' \
      -e 's/#cba6f7/#d3869b/g' \
      -e 's/#94e2d5/#89b482/g' \
      -e 's/#f38ba8/#ea6962/g' \
      -e 's/#74c7ec/#7daea3/g' \
      -e 's/#ffb496/#e1875c/g' \
      -e 's/#cdd6f4/#d4be98/g' \
      -e 's/#45475a/#504945/g' \
      {} +

    # Raw ANSI truecolor sequences, e.g. `\033[38;2;203;166;247m`, used by the
    # CLI commands. Semicolon-delimited so it cannot touch the NewRGBColor calls.
    find internal cmd -name '*.go' -exec sed -i \
      -e 's/203;166;247/211;134;155/g' \
      -e 's/166;227;161/169;182;101/g' \
      -e 's/108;112;134/124;111;100/g' \
      -e 's/249;226;175/216;166;87/g' \
      -e 's/166;173;200/189;174;147/g' \
      -e 's/148;226;213/137;180;130/g' \
      -e 's/137;180;250/125;174;163/g' \
      {} +
  '';

  # main.version feeds the `dbterm version` output.
  ldflags = [ "-X" "main.version=${finalAttrs.version}" ];

  # The test suite drives live database, backup and remote-transfer flows.
  doCheck = false;

  meta = {
    description = "Keyboard-first terminal database workbench for PostgreSQL, MySQL/MariaDB, SQLite, Turso and D1";
    homepage = "https://github.com/shreyam1008/dbterm";
    license = lib.licenses.mit;
    mainProgram = "dbterm";
    platforms = lib.platforms.unix;
  };
})
