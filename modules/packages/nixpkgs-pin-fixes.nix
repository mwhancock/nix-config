# Local workarounds for packages that do not build on the current nixpkgs pin.
#
# Each entry names the upstream issue and fix, and is guarded so it becomes a
# no-op once the pin carries that fix. Delete the entry (and this file, when it
# is empty) rather than letting the workaround live forever.
{ lib, ... }:

{
  # gtk2 (attribute `gtk+`) is marked broken on this pin while its removal is
  # staged for NixOS 27.05 (NixOS/nixpkgs#410814). onlyoffice-desktopeditors
  # still lists gtk2 in buildInputs -- it is one of the prebuilt .deb's runtime
  # libraries -- so the whole system closure refuses to evaluate:
  #
  #   error: Refusing to evaluate package 'gtk+-2.24.33' ... because it has problems:
  #   - broken: gtk2 will be removed ...
  #
  # Nothing in this configuration can migrate onlyoffice off gtk2, and dropping
  # the package would be a bigger change than the warning is worth. Warn rather
  # than fail, so evaluation succeeds and the notice keeps appearing at every
  # rebuild until the pin carries an onlyoffice that has dropped the dependency.
  # Delete this block then.
  #
  # mkDefault is load-bearing. nixpkgs.config is merged by a custom type that
  # discards every definition below the highest priority, so a plain
  # `nixpkgs.config = { ... }` here would silently drop nixarchy's own
  # `lib.mkDefault { allowUnfree = true; }` and every unfree app (jocalsend,
  # the browsers) would start failing licence checks. At the same priority the
  # two definitions are merged instead.
  nixpkgs.config = lib.mkDefault {
    problems.handlers."gtk+".broken = "warn";

    # pybars3 0.9.7 is flagged for CVE-2026-119716 (code injection through
    # bracketed path segments in a Handlebars template). It reaches the closure
    # only through kikit, which uses it for panelization templates it reads
    # from the user's own config -- exploiting the CVE needs a template from an
    # untrusted source, and there is no fixed pybars3 release to move to.
    # Permit that one derivation rather than disabling kikit; remove the entry
    # once nixpkgs carries a fix or kikit drops the dependency.
    permittedInsecurePackages = [ "python3.14-pybars3-0.9.7" ];
  };

  # ---------------------------------------------------------------------------
  # IntelliJ IDEA is jetbrains.idea, NOT intellij-idea-oss.
  #
  # intellij-idea-oss was tried and does not work on this pin. Two separate
  # reasons, both of which cost a long build to find out:
  #
  #   1. It is marked insecure (NIXPKGS-2026-2269, multiple known
  #      vulnerabilities in 2025.3.4). nixpkgs has stopped updating the package
  #      and says so in its own error message. The default handler REFUSES to
  #      evaluate it, which takes the whole system closure down with it.
  #
  #   2. It is a SOURCE build, and it does not compile. Its own
  #      verify_class_file_versions step rejects the Java 8 class files in the
  #      bundled Groovy jars, and once that step is skipped the Kotlin
  #      compilation fails with "Opt-in requirement marker
  #      org.jetbrains.kotlin.analysis.api.KaIdeApi is unresolved" -- the build
  #      scripts need Kotlin 2.2.x and this pin ships 2.4.21, which no longer
  #      carries those analysis-API markers.
  #
  # jetbrains.idea is IDEA 2026.2.4, the unified free distribution JetBrains
  # published after discontinuing the separate Community build. It is a
  # prebuilt binary rather than a source build, it is not marked insecure, it
  # is on the binary cache, and nixpkgs keeps it current.
  #
  # So nothing special is needed for it: no insecure permission, no build-step
  # skip, no Kotlin pin. If intellij-idea-oss is ever added back, expect all
  # three problems to return.
  # ---------------------------------------------------------------------------

  nixpkgs.overlays = [
    (
      final: prev:
      let
        # Shared by both Python package sets: the system closure reaches
        # pyopenjtalk-plus through python3Packages (piper-tts, calibre), and
        # python314Packages is a separate attribute set even though python3 is
        # 3.14 here, so fixing one does not fix the other.
        fixPyopenjtalk = super: super.pyopenjtalk-plus.overrideAttrs (old:
          lib.optionalAttrs
            (!(builtins.any (p: (p.name or "") == "fix-cython-3.3.0.patch") (old.patches or [ ]))) {
            patches = (old.patches or [ ]) ++ [
              (prev.fetchpatch {
                name = "fix-cython-3.3.0.patch";
                url = "https://github.com/tsukumijima/pyopenjtalk-plus/commit/90b644f9e9d397882e6eafe4dcd1843a4fde6a63.patch";
                includes = [ "tests/test_frontend.py" ];
                hash = "sha256-Jb7T/bRUHxqwBLwV6xYC/teaFHm5GmqJxA7sCX+oiNI=";
              })
            ];
          });
      in
      {
        # gearlever does not build on the current pin.
        #
        # Since Python packages are built with __structuredAttrs, makeWrapperArgs
        # is handed to wrapPythonPrograms as a real Bash array rather than a
        # string that gets word-split and expanded. gearlever's expression still
        # passes the two old-style elements
        #
        #   "\${gappsWrapperArgs[@]}"          -- meant to be expanded at fixup time
        #   "--prefix PATH : /nix/store/..."   -- several arguments packed in one
        #
        # so the wrapper is generated with the former as a literal argument and
        # the latter unsplit. makeCWrapper rejects both, and the build dies in
        # fixupPhase:
        #
        #   makeCWrapper: Unknown argument ${gappsWrapperArgs[@]}
        #
        # NixOS/nixpkgs#576910, fixed by NixOS/nixpkgs#575801. Apply the same
        # shape without copying gearlever's dependency list: expand
        # gappsWrapperArgs from preFixup, and split the packed --prefix back
        # into one list element per argument.
        gearlever = prev.gearlever.overrideAttrs (old:
          let
            gappsArg = "\${gappsWrapperArgs[@]}";
          in
          lib.optionalAttrs (builtins.elem gappsArg old.makeWrapperArgs) {
            preFixup = (old.preFixup or "") + ''
              makeWrapperArgs+=("''${gappsWrapperArgs[@]}")
            '';

            makeWrapperArgs = builtins.concatMap (arg:
              if arg == gappsArg then [ ]
              else
                let
                  packed = builtins.match "--prefix PATH : (.*)" arg;
                in
                if packed == null then
                  [ arg ]
                else
                  [ "--prefix" "PATH" ":" (builtins.head packed) ]
            ) old.makeWrapperArgs;
          });

        # udiskie's test_is_valid caches a password with a one-second keyring
        # timeout, then asserts the cache is still non-empty after a delete and
        # a re-add:
        #
        #   AssertionError: <udiskie.cache.PasswordCache object ...> is not true
        #
        # A whole-machine rebuild puts this test on the same cores as niri's
        # and quickshell's check phases, and if more than a second passes
        # between the write and the check the key has expired by design. The
        # same sequence passes when run by hand on this kernel, so it is a
        # scheduling flake, not a keyutils or kernel change. Disable that one
        # test and keep the other thirteen. nixarchy adds its own (stale,
        # harmless) test_list_keys entry on top; this is the test that fails.
        # Drop the entry once the test has a timeout that survives a parallel
        # build.
        udiskie = prev.udiskie.overridePythonAttrs (old: {
          disabledTests = (old.disabledTests or [ ]) ++ [ "test_is_valid" ];
        });

        # dwarfs does not build against libarchive 3.8.10, which the pin
        # picked up. Since libarchive/libarchive#3354, archive_write_close()
        # returns ARCHIVE_FATAL for a writer that has already failed.
        # dwarfsextract's close() then threw before joining its I/O thread,
        # and destroying a joinable std::thread calls std::terminate(). The
        # pwb, raw and xar format tests abort with:
        #
        #   terminate called without an active exception
        #
        # Apply the upstream fix, mhx/dwarfs#391, which joins the thread
        # first and rethrows afterwards. NixOS/nixpkgs#585413, fixed by
        # NixOS/nixpkgs#586760 (still open at the time of writing).
        #
        # 0.15.10 carries the fix in its own source, so matching on the patch
        # name no longer detects a pin that has it: there is no patch to find,
        # and applying ours to a tree that already contains the change fails
        # with "Reversed (or previously applied) patch detected" and ignores
        # all three hunks. Gate on the version instead -- 0.15.10 is the first
        # release with the fix, and 0.15.8, the pin this workaround was written
        # for, still needs it.
        dwarfs = prev.dwarfs.overrideAttrs (old:
          lib.optionalAttrs (lib.versionOlder old.version "0.15.10") {
            patches = (old.patches or [ ]) ++ [
              (prev.fetchpatch {
                name = "dwarfs-libarchive-3.8.10-fix.patch";
                url = "https://github.com/mhx/dwarfs/commit/0f5a7720f03dbb2e2fb12300272826fb458aac5f.patch?full_index=1";
                hash = "sha256-laGlfPZgfG5Xn8Se/7XTK3wYg0hhsOMQhzWTlwBZQR8=";
              })
            ];
          });

        # pyopenjtalk-plus fails one test under Cython 3.3: the generated type
        # check raises "Expected str, got int" before the package's own
        # "must be str" check, so the test's regex no longer matches.
        #
        # NixOS/nixpkgs#576442, fixed by NixOS/nixpkgs#576063, which carries the
        # upstream commit below limited to tests/test_frontend.py. Match on the
        # patch name so a pin that already has it is left alone.
        python3Packages = prev.python3Packages.overrideScope (self: super: {
          pyopenjtalk-plus = fixPyopenjtalk super;
        });

        python314Packages = prev.python314Packages.overrideScope (self: super: {
          pyopenjtalk-plus = fixPyopenjtalk super;
        });

        # calibre's build test does `import speechd` and fails with
        # ModuleNotFoundError because speech-dispatcher's Python bindings are
        # not built. With strictDeps the interpreter sits in buildInputs, so it
        # is not on PATH while configure looks for it.
        #
        # NixOS/nixpkgs#576062 moves python3Packages.python from buildInputs to
        # nativeBuildInputs for the same reason. Guarded on it still being in
        # buildInputs so it is a no-op once the pin carries the fix.
        speechd = prev.speechd.overrideAttrs (old:
          lib.optionalAttrs (builtins.elem prev.python3Packages.python old.buildInputs) {
            nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.python3Packages.python ];
            buildInputs = lib.remove prev.python3Packages.python old.buildInputs;
          });

        # Saber 1.35.0 (current nixpkgs) is built with Flutter 3.44, which does
        # not distinguish stylus input from touch on Linux. Saber 1.36.0 updated
        # to Flutter 3.47 and gained Linux stylus pressure/button support
        # (saber-notes/saber#1805, flutter/flutter#186831). nixpkgs has not
        # caught up, so build 1.37.1 from source until it does.
        #
        # Patches on top add a custom stylus cursor dot, fix rear-eraser
        # styluses, disable Impeller for smooth strokes, add a scrollbar to the
        # background pattern selector, and force the app to run under XWayland
        # (GDK_BACKEND=x11) because Flutter's Linux GTK embedder does not
        # reliably deliver stylus/tablet events under native Wayland.
        saber =
          if lib.versionAtLeast prev.saber.version "1.36.0" then
            prev.saber
          else
            final.callPackage ./saber.nix { };
      }
    )
  ];
}
