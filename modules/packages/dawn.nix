# dawn: a distraction-free terminal writing environment with live markdown
# rendering. Not in nixpkgs, so built from source here.
#
# dawn vendors its markdown/regex/YAML stack as git submodules (pcre2,
# utf8proc, nanosvg, cyaml) and builds them with CMake, so the source has to
# come down with `fetchSubmodules = true`.
{ lib
, stdenv
, cmake
, pkg-config
, curl
, fetchFromGitHub
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "dawn";
  version = "0.1.3";

  src = fetchFromGitHub {
    owner = "andrewmd5";
    repo = "dawn";
    rev = "33e15d81bcd727b2f8fde58ba95c1f1c0b4de3de";
    hash = "sha256-A3wsBHrlW7sKmDtDrmmToNTtPHekbNk/wii9fjdZgcM=";
    fetchSubmodules = true;
  };

  nativeBuildInputs = [ cmake pkg-config ];

  # The POSIX backend talks HTTP through libcurl.
  buildInputs = [ curl ];

  # Compiled in and printed by `dawn -v`.
  cmakeFlags = [ "-DDAWN_VERSION=${finalAttrs.version}" ];

  # Upstream promotes every warning to an error (-Werror). GCC 15 warns about
  # a few things the release was not built against, which would fail the build
  # for no reason; drop -Werror rather than pin an older compiler.
  postPatch = ''
    substituteInPlace CMakeLists.txt --replace-fail '-Werror' ""
  '';

  # The vendored pcre2/utf8proc/cyaml subprojects install their own headers,
  # static libraries, CMake configs and pkg-config files into $out alongside
  # the dawn binary. Only the binary is wanted, and pcre2's .pc files join
  # their paths with a doubled slash, which trips Nix's broken-path check.
  postInstall = ''
    rm -rf $out/lib $out/include
    rm -f $out/bin/pcre2-config
  '';

  meta = {
    description = "Distraction-free terminal writing environment with live markdown rendering";
    homepage = "https://github.com/andrewmd5/dawn";
    license = lib.licenses.mit;
    mainProgram = "dawn";
    platforms = lib.platforms.unix;
  };
})
