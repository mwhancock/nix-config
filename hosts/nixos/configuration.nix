# The laptop: Minisforum V3 (MB8), AMD Ryzen 7 8840U (Hawk Point), 1 TB NVMe.
#
# This host replaced hosts/mfv3, which described a DIFFERENT disk layout and
# must never be built for this machine. Two specific hazards are carried
# forward from that file and are deliberately absent here:
#
#   disko.  hosts/mfv3/disko-config.nix declares /dev/nvme0n1 as btrfs with
#           subvolumes and formatOptions. This machine is ext4 on p2. Running
#           disko against the old file destroys the installation. This host
#           imports hardware-configuration.nix directly and imports no disko
#           module, so `disko` has nothing to act on.
#
#   Limine.  hosts/mfv3 also enabled boot.loader.limine and blacklisted
#           snd_acp_pci while forcing the ASUS "alc256-asus-aio" model. This is
#           an ALC245 laptop whose audio runs through SOF; snd_acp_pci is
#           loaded and in use by snd_amd_acpi_mach right now. The bootloader
#           stays systemd-boot and the audio stack is left alone.
#
# What IS kept from hosts/mfv3: the packages and services chosen during the
# migration review, fish as the login shell, and the personal dotfiles.
{ config, lib, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/desktop
    ../../modules/hardware
    ../../modules/packages
    # A directory in imports resolves to its default.nix and nothing else, so a
    # second module in modules/packages has to be named explicitly. This one is
    # an overlay that keeps a few applications uninstalled -- see the file.
    ../../modules/packages/removed.nix
    # Overlays working around packages that do not build on the current
    # nixpkgs pin. Delete each once the upstream fix is in the pin -- see the
    # file.
    ../../modules/packages/nixpkgs-pin-fixes.nix
    ../../modules/security
    ../../modules/services
    # The LAMP stack for the school database course. A directory import
    # resolves to default.nix only, so this file has to be named.
    ../../modules/services/lamp.nix
    ../../modules/shell
  ];

  networking.hostName = "nixos";

  # The installer chose this; the hardware config above and this value are the
  # reason the migration does not touch the disk.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = pkgs.linuxPackages_latest;

  time.timeZone = "America/St_Johns";

  # Kept from the live system, NOT from hosts/mfv3. The old file set
  # i18n.defaultLocale = "en_CA.UTF-8"; the running system never did, and
  # changing locale is not part of a dotfiles migration.
  i18n.defaultLocale = lib.mkDefault "en_US.UTF-8";

  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  nix.settings.substituters = [ "https://winapps.cachix.org" ];
  nix.settings.trusted-public-keys = [ "winapps.cachix.org-1:HI82jWrXZsQRar/PChgIx1unmuEsiQMQq+zt05CD36g=" ];

  # ------------------------------------------------------- Build resources
  #
  # Parallelism is capped deliberately. The nixpkgs defaults (`max-jobs =
  # auto`, `cores = 0`) let one large C++ derivation -- bambu-studio,
  # orca-slicer, a browser -- spawn one compiler per core. Sixteen of them
  # exhausted this machine's 31 GiB and had systemd-oomd kill the whole
  # terminal mid-rebuild. Four of each keeps the peak well inside RAM:
  # builds are slower, not fatal.
  nix.settings.max-jobs = 4;
  nix.settings.cores = 4;

  # Disk-backed swap under the RAM-only zram device. zram gives no real
  # headroom under memory pressure -- its pages live in RAM -- so a large
  # build could still OOM; this adds capacity. Priority 1 keeps zram (the
  # nixarchy default, priority 5) in front of it. 16 GiB on /; the number is
  # MiB. hardware-configuration.nix ships `swapDevices = [ ];`, and list
  # options merge, so this is the whole list.
  swapDevices = [{
    device = "/swapfile";
    size = 16384;
    priority = 1;
  }];

  # ---------------------------------------------------------------- Nixarchy
  #
  # `user` is what puts mark in the `input` group (dictation, game controllers).
  # hosts/mfv3 never set it and its own extraGroups list omitted input, so
  # building the old config would have DROPPED the group the live system has.
  programs.nixarchy = {
    enable = true;
    user = "mark";
    installerManaged = false;

    # This is where nixarchy-apply copies the app selection before rebuilding,
    # and it derives hosts/<name> from `uname -n`. The hostname is "nixos" and
    # this directory is hosts/nixos, so the two agree.
    flake = "/etc/nixos";
  };

  services.udev.packages = with pkgs; [
    platformio-core.udev
    openocd # optional, but useful if you use hardware debuggers
  ];

  # ----------------------------------------------------------- Local AI
  #
  # Kept per the migration review. The old services/ollama.nix is NOT imported:
  # it ran services.ollama with ollama-vulkan and auto-loaded four models at
  # activation. nixarchy's localAi provides the same daemon plus the opencode
  # and nvim integrations, and the live system already had it enabled.
  programs.nixarchy.localAi = {
    enable = true;
    # 32768, not 65536: this env value overrides a model's own num_ctx, and the
    # 27B at 64k needs ~26 GB (17 GB weights + ~9 GB q8_0 KV cache) against
    # 23 GiB available. It also has to hold PLAN.md (~10k tokens) plus the
    # conversation. 32k leaves room for a full tutoring session on the 9B.
    contextWindow = 32768;
    acceleration = "vulkan";
  };

  services.ollama.environmentVariables.OLLAMA_IGPU_ENABLE = "1";
# Extended timeout for slow integrated graphics workloads (override nixarchy default of "30m")
services.ollama.environmentVariables.OLLAMA_KEEP_ALIVE = lib.mkForce "1h";

  hardware.amdgpu.opencl.enable = true;

  # ------------------------------------------------------------------ User
  #
  # hosts/mfv3/users/mark.nix listed "root", which is not something a desktop
  # account should hold, and omitted "input". Neither belongs in a dotfiles
  # migration, in opposite directions.
  users.users.mark = {
    isNormalUser = true;
    description = "mark";

    # fish, chosen during the migration review. The live system used bash.
    # `interactiveShellInit` is deliberately not set: the vendored
    # dotfiles/fish/.config/fish/config.fish already handles starship, direnv
    # and zoxide.
    shell = pkgs.fish;

    # extraGroups is the live system's list, verbatim, minus "input".
    #
    # "input" is supplied by programs.nixarchy.user above, which is why the
    # old hosts/mfv3/users/mark.nix -- which omitted it -- would have dropped
    # the group the live system has. Listing it here as well produced
    # extraGroups = [ "input" "wheel" "networkmanager" "input" "libvirtd" ],
    # a duplicate. The membership is identical either way; the duplicate is
    # just noise in every later diff.
    #
    # "libvirtd" is the one addition: you kept libvirt, and virtualisation's
    # qemu groups are not applied to non-root accounts automatically.
    #
    # hosts/mfv3 also listed "root". Deliberately not carried over.
    #
    # "dialout" owns /dev/ttyACM0 (mode 660, root:dialout), which is what
    # avrdude opens when the Arduino IDE uploads. Without it the upload fails
    # with "cannot open port /dev/ttyACM0: Permission denied".
    extraGroups = [ "wheel" "networkmanager" "dialout" ];
  };

  # No password is declared here. The account's password was set with `passwd`
  # and lives in /etc/shadow; declaring one would either overwrite it or, as
  # hosts/mfv3 did with initialPassword = "1234", reset it to something public.
  # services/openssh keeps the machine reachable either way.

  # Bluetooth LE mice lose their bond across suspend/wake: the USB controller
  # is reset on resume (kernel 7.3). Keep it from autosuspending, tolerate
  # re-pairing, and power-cycle it after resume.
  boot.extraModprobeConfig = "options btusb enable_autosuspend=0";
  hardware.bluetooth.settings = {
    General.JustWorksRepairing = "always";
    General.FastConnectable = true;
  };
  powerManagement.resumeCommands = ''
    ${pkgs.util-linux}/bin/rfkill block bluetooth
    sleep 1
    ${pkgs.util-linux}/bin/rfkill unblock bluetooth
  '';

  # stateVersion is the live system's 26.05. hosts/mfv3 said 25.11, which is a
  # DOWNGRADE -- NixOS uses this to decide which migrations still apply, and
  # moving it backwards is never safe.
  system.stateVersion = "26.05";
}
