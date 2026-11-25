# Home Assistant + Mosquitto (MQTT) for the ESP32-C6 / SHT40 sensor demo.
#
# Native NixOS modules rather than Docker or a VM: the broker and Home
# Assistant are siblings on this host, so there is no container networking or
# bridge to configure, and the whole thing is declared here instead of in a
# container runtime.
#
# Data path:
#
#   ESP32-C6 (SHT40) --publish--> mosquitto :1883 --subscribe--> Home Assistant
#                                                        dashboard :8123
#
# Both listen on all interfaces, so over the presentation hotspot the ESP32 and
# the phone reach them at the laptop's hotspot address (10.42.0.1 if the laptop
# is the access point).
{ config, lib, pkgs, ... }:

{
  # -------------------------------------------------------------- MQTT broker
  #
  # Mosquitto 2.x is per-listener. One plain listener on 1883, reachable from
  # the hotspot. Anonymous is deliberate for the demo: omitPasswordAuth drops
  # the generated password plugin entirely so there is no half-configured auth
  # to trip over.
  services.mosquitto = {
    enable = true;
    persistence = true;
    settings.persistence_location = "/var/lib/mosquitto/";

    listeners = [
      {
        port = 1883;
        # Listen on 0.0.0.0/:: (address defaults to unset) so the ESP32 can
        # publish to it.
        omitPasswordAuth = true;
        settings.allow_anonymous = true;
      }
    ];
  };

  # ---------------------------------------------------------- Home Assistant
  #
  # `mqtt` must be in extraComponents so paho-mqtt is pulled into the package;
  # without it the MQTT integration cannot start. `met` and `default_config`
  # mirror the module's own defaults and are required for onboarding.
  #
  # The broker connection is NOT declared here: on this HA version `mqtt` is a
  # config-flow-only integration (config_flow = true, single_config_entry =
  # true), and its YAML schema only accepts per-entity platform keys. Writing
  # `mqtt.broker` in configuration.yaml is rejected with "'broker' is an
  # invalid option for 'mqtt'" and setup fails. Add it once in the UI:
  # Settings -> Devices & Services -> Add Integration -> MQTT, broker
  # 127.0.0.1:1883. The entry lives in /var/lib/hass/.storage and survives
  # nixos-rebuild, reboot and rollback; it is the one part of this setup that
  # cannot be expressed in Nix.
  services.home-assistant = {
    enable = true;
    extraComponents = [ "default_config" "met" "mqtt" ];

    # Optional integrations that default_config's discovery (zeroconf/ssdp/dhcp)
    # probes for, but whose Python deps nixpkgs does not bundle. Without them
    # every probe logs "Error occurred loading flow for integration X: No module
    # named 'Y'" -- over 1400 lines in a single boot here. Providing the deps
    # lets the flows load and the log stays quiet. Covers apple_tv, cast,
    # androidtv, IPP/printer discovery, google_translate (gtts) and
    # radio_browser (radios).
    extraPackages = ps: with ps; [
      pyatv            # apple_tv
      pychromecast     # cast
      androidtvremote2 # androidtv
      brother          # printer discovery
      pyipp            # printer discovery
      gtts             # google_translate TTS
      radios           # radio_browser
    ];

    config = {
      default_config = { };
    };
  };

  # Neither module opens its port for you, and services.home-assistant.openFirewall
  # no longer exists on this pin (the port is not knowable at eval time). These
  # are what the ESP32 and the phone need over the hotspot.
  networking.firewall.allowedTCPPorts = [ 1883 8123 ];
}
