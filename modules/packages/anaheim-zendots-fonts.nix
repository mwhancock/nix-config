# Anaheim and Zen Dots, from the Google Fonts repository.
#
# WHY A LOCAL PACKAGE RATHER THAN nixpkgs' google-fonts
#
# Neither family is in nixpkgs by name:
#
#   nix search nixpkgs anaheim   -> nothing
#   nix search nixpkgs zen-dots -> nothing
#
# The obvious alternative is the google-fonts package, which installs the whole
# Google Fonts catalogue. It was measured on this machine and rejected:
#
#   2.3 GB, 3,847 files, for two families.
#
# Worse, google-fonts ships its own copies of the emoji fonts:
#
#   NotoColorEmoji-Regular.ttf
#   NotoEmoji[wght].ttf
#
# The system's working emoji font is a different file -- NotoColorEmoji.ttf, from
# noto-fonts-color-emoji -- and fontconfig resolves "emoji" to it today:
#
#   $ fc-match emoji
#   NotoColorEmoji.ttf: "Noto Color Emoji" "Regular"
#
# Adding google-fonts puts a second, differently-named Noto Color Emoji into the
# same search path, and the resolution above stops being reliable. This is the
# known upstream bug, and it is a regression on a system where emoji currently
# work:
#
#   https://github.com/NixOS/nixpkgs/issues/395019
#   https://github.com/NixOS/nixpkgs/issues/327846
#
# So this package fetches the two families directly instead. The commit is the
# one nixpkgs' own google-fonts is pinned to, so these files are byte-identical
# to the ones that package would have installed -- the difference is only how
# many of them arrive.
#
# WHAT THIS DOES AND DOES NOT REACH
#
# Adding this to fonts.packages registers it with fontconfig, which is what
# GTK, Qt, browsers, terminals and Electron read. It also lands in
# /run/current-system/sw/share/X11/fonts, because the fonts.fontDir module
# links every font in fonts.packages there -- and nixpkgs' flatpak patch falls
# back to exactly that directory when /usr/share/fonts does not exist, which on
# NixOS it never does. Flatpak apps therefore see these families too.
#
# OnlyOffice is the exception and is not reached by fontconfig at all: it walks
# a fixed list of directories itself and ignores fontconfig. The mirror in
# homeManagerModules/core/fonts.nix is what puts these files where it looks.
# That is why this package has to be added to both lists.
{ lib
, stdenvNoCC
, fetchurl
}:

let
  # The google/fonts commit that nixpkgs' google-fonts package is pinned to.
  # Same upstream snapshot, two files out of it.
  rev = "5174b3333331c966c38f4355d50b03ca1c1df2f9";

  base = "https://raw.githubusercontent.com/google/fonts/${rev}";

  # Anaheim is a VARIABLE font, and upstream's filename carries the axis
  # marker: "Anaheim[wght].ttf". Brackets are illegal in a nix store path
  # name, so it is fetched under a plain name and restored at install time.
  #
  # The filename is cosmetic to both consumers -- fontconfig and OnlyOffice
  # read the name table inside the font, not the file's name -- but restoring
  # it keeps the file identical to the one google-fonts would have installed,
  # which matters if this ever gets compared against that package's output.
  #
  # The stored file is named "Anaheim.ttf" rather than something derived from
  # the upstream name, because a store path name has to survive the round trip
  # through a URL without further escaping.
  anaheim = fetchurl {
    url = "${base}/ofl/anaheim/Anaheim%5Bwght%5D.ttf";
    name = "Anaheim.ttf";
    hash = "sha256-Tc+URdbWeRN32lB5dx71Zavxmh2Thp1qRtzVNBlEoFg=";
  };

  zenDots = fetchurl {
    url = "${base}/ofl/zendots/ZenDots-Regular.ttf";
    hash = "sha256-L4Gp9MJvMC2HpAeS4EjNcZPIhqpQ+meSpLT7YmbCVgk=";
  };

  # Both families are OFL licensed, and the licence text travels with the
  # fonts rather than only being referenced from a URL.
  anaheimLicense = fetchurl {
    url = "${base}/ofl/anaheim/OFL.txt";
    name = "anaheim-OFL.txt";
    hash = "sha256-6KHPIIgtDMJ9lde1NT/cpqKpJafeRB4v8HcIgfiFi50=";
  };

  zenDotsLicense = fetchurl {
    url = "${base}/ofl/zendots/OFL.txt";
    name = "zendots-OFL.txt";
    hash = "sha256-MbRhqd5/W0zrmIsB1s5NkxgYA5TLXaz/W/CMVX88t6A=";
  };
in

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "anaheim-zendots-fonts";

  # The upstream snapshot date, matching nixpkgs' own google-fonts version
  # string (0-unstable-2026-03-13).
  version = "2026-03-13";

  dontBuild = true;

  # The sources are individual font and licence files, not an archive, so there
  # is nothing to unpack. The install phase reads them from their store paths
  # directly, which is why they are listed here as well -- stdenv requires
  # $src or $srcs to point at something.
  dontUnpack = true;
  srcs = [
    anaheim
    zenDots
    anaheimLicense
    zenDotsLicense
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/fonts/truetype

    install -m 444 ${zenDots} "$out/share/fonts/truetype/ZenDots-Regular.ttf"

    # Restored to the upstream name, brackets and all.
    install -m 444 ${anaheim} "$out/share/fonts/truetype/Anaheim[wght].ttf"

    mkdir -p $out/share/doc/${finalAttrs.pname}
    install -m 444 ${anaheimLicense} "$out/share/doc/${finalAttrs.pname}/Anaheim-OFL.txt"
    install -m 444 ${zenDotsLicense} "$out/share/doc/${finalAttrs.pname}/ZenDots-OFL.txt"

    runHook postInstall
  '';

  meta = {
    description = "Anaheim and Zen Dots font families from Google Fonts";
    homepage = "https://fonts.google.com/specimen/Anaheim";
    license = lib.licenses.ofl;
    platforms = lib.platforms.unix;
  };
})
