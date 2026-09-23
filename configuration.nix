# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ config, pkgs, lib, inputs, ... }:

{
  imports =
    [ # Include the results of the hardware scan.
      ./hardware-configuration.nix
    ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # Kernel + NVIDIA driver come from nixos-unstable; the rest of the system
  # stays on 26.05. Kernel 7.2 dropped strncpy() from <linux/string.h>, which
  # breaks the 595.x NVIDIA module that 26.05 ships. Unstable's bleeding_edge
  # driver (615.x) builds fine on 7.2. hardware.nvidia.package below follows
  # this kernel set, so the module always matches the kernel.
  # To go back to all-stable: pkgs.linuxPackages_latest once 26.05 has a 615+
  # driver, or pkgs.linuxPackages_6_18 (LTS, works with 595) if unstable breaks.
  boot.kernelPackages =
    (import inputs.nixpkgs-unstable {
      system = pkgs.stdenv.hostPlatform.system;
      config.allowUnfree = true;
    }).linuxPackages_latest;
  # Fix backlight control on this ASUS AMD laptop: force the GPU's native
  # backlight interface (amdgpu_bl0) instead of the non-working acpi_video0.
  boot.kernelParams = [ "acpi_backlight=native" ];
  networking.hostName = "nixos"; # Define your hostname.
  # WiFi is handled by NetworkManager (below). Do NOT also enable
  # networking.wireless (wpa_supplicant) — the two conflict over the radio.

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking
  networking.networkmanager.enable = true;
  # Keep WiFi at full power even when idle, so SSH stays reachable with the
  # lid closed (powersave can throttle/drop the radio when nothing is
  # actively using it).
  networking.networkmanager.wifi.powersave = false;
  hardware.enableRedistributableFirmware = true;
  hardware.enableAllFirmware = true;
  # Set your time zone.
  time.timeZone = "Asia/Kolkata";
 
  #flakes and experimental features
  nix.settings.experimental-features = ["nix-command" "flakes" ];

  # Keep the Nix store from growing forever. `programs.nh.clean` below owns
  # scheduled garbage collection, so don't also enable `nix.gc.automatic`.
  nix.settings.auto-optimise-store = true;

  # Binary caches for Hyprland + Noctalia/Quickshell (skips compiling from source).
  nix.settings.extra-substituters = [
    "https://hyprland.cachix.org"
    "https://noctalia.cachix.org"
  ];
  nix.settings.extra-trusted-public-keys = [
    "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
    "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
  ];

  # Hyprland: tiling Wayland compositor.
  programs.hyprland = {
    enable = true;
    package = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
    xwayland.enable = true;
  };

  security.wrappers.Hyprland.enable = lib.mkForce false;

  xdg.portal.config.hyprland = {
    default = [
      "hyprland"
      "gtk"
    ];
    "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
    "org.freedesktop.impl.portal.Settings" = [ "gtk" ];
    "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
  };
  # Helpful for the shell's widgets (bluetooth/battery toggles).
  hardware.bluetooth.enable = true;
  services.upower.enable = true;

  # Select internationalisation properties.
  i18n.defaultLocale = "en_IN";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_IN";
    LC_IDENTIFICATION = "en_IN";
    LC_MEASUREMENT = "en_IN";
    LC_MONETARY = "en_IN";
    LC_NAME = "en_IN";
    LC_NUMERIC = "en_IN";
    LC_PAPER = "en_IN";
    LC_TELEPHONE = "en_IN";
    LC_TIME = "en_IN";
  };

  # Enable the X11 windowing system (kept for XWayland and X11 apps).
  # You can disable this if you're only using the Wayland session.
  services.xserver.enable = true;

  # Enable the KDE Plasma Desktop Environment.
  services.displayManager.sddm.enable = true;
  services.desktopManager.plasma6.enable = true;

  # Keep browser credentials encrypted and available in Hyprland sessions.
  # SDDM unlocks the login keyring with the user's login password.
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.sddm.enableGnomeKeyring = true;

  # Phone-desktop integration: notifications, file sharing, clipboard, and media controls.
  programs.kdeconnect.enable = true;

  # Configure keymap in X11
  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  # NVIDIA: hybrid graphics (AMD iGPU drives the display, RTX 3060 dGPU on demand).
  hardware.graphics.enable = true;
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    modesetting.enable = true;
    # dGPU power management. finegrained=true drops the dGPU to D3cold (fully
    # off) when idle — but the external HDMI port is wired through the dGPU, so
    # D3cold makes that port electrically dead (monitor shows standby, kernel
    # sees no connector). With finegrained=false the dGPU stays enumerable so
    # the HDMI output works, at a small idle-battery cost. If the external is
    # still not detected after rebuild+relog+replug, set enable=false too.
    powerManagement.enable = true;
    powerManagement.finegrained = false;
    # Open kernel modules: recommended for Ampere (RTX 30) and newer.
    open = true;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.bleeding_edge;

    prime = {
      offload = {
        enable = true;
        enableOffloadCmd = true; # provides the `nvidia-offload` command
      };
      # Bus IDs: NVIDIA at 01:00.0, AMD iGPU at 05:00.0
      nvidiaBusId = "PCI:1:0:0";
      amdgpuBusId = "PCI:5:0:0";
    };
  };

  # ASUS laptop control: asusd (fans/LEDs/power profiles) + supergfxd (GPU mode
  # switching). Switch modes with `supergfxctl -m <Integrated|Hybrid|...>`:
  #   Integrated = dGPU fully OFF (best battery)   Hybrid = offload (default)
  services.asusd.enable = true;
  services.supergfxd.enable = true;
  # asusd's sandboxed service expects /etc/asusd to exist, or it fails to start.
  systemd.tmpfiles.rules = [ "d /etc/asusd 0755 root root - -" ];

  # Enable CUPS to print documents.
  services.printing.enable = true;

  # Firmware updates for laptop/SSD/peripherals: `fwupdmgr refresh` then
  # `fwupdmgr update`.
  services.fwupd.enable = true;

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # If you want to use JACK applications, uncomment this
    #jack.enable = true;

    # use the example session manager (no others are packaged yet so this is enabled by default,
    # no need to redefine it in your config for now)
    #media-session.enable = true;
  };

  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users."deepak" = {
    isNormalUser = true;
    description = "Deepak";
    extraGroups = [ "networkmanager" "wheel" "docker" ];
    packages = with pkgs; [
      kdePackages.kate
    #  thunderbird
    ];
  };

  # Install firefox.
  programs.firefox.enable = true;

  # Enable Docker.
  virtualisation.docker = {
    enable = true;
    # Reclaim disk space by removing unused images/containers weekly.
    autoPrune.enable = true;
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [
    "antigravity"
    "claude"
    "nvidia-x11"
    "nvidia-settings"
    "nvidia-persistenced"
  ];
  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
  #  vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
  #  wget
  # Web Browser
    (google-chrome.override {
      commandLineArgs = "--password-store=gnome-libsecret --disable-accelerated-video-decode --disable-features=VaapiVideoDecoder,VaapiVideoEncoder";
    })

    # Text Editor / IDE
    vscode
    # Used by the hand-written user unit ~/.config/systemd/user/code-server.service
    # via /run/current-system/sw/bin/code-server (keeps it GC-safe; see below).
    code-server
    ((antigravity.override {
      commandLineArgs = "--disable-gpu-sandbox";
    }).fhs)
    
    claude-code
    # Modern CLI tools (companions to starship/zoxide/fzf/yazi/bat)
    ripgrep   # fast grep (rg)
    fd        # fast, friendly `find`
    eza       # modern `ls` with icons/git
    btop      # pretty resource monitor
    tldr      # concise command examples
    libva-utils # `vainfo` for checking the active video acceleration driver
    uxplay      # AirPlay mirroring receiver (mirror macOS/iOS display here)

    # Development Tools
    git
    nodejs_22
    php85
    (python3.withPackages (pythonPackages: with pythonPackages; [
      pip
    ]))
    uv
    sshfs

    #spotify
    # Spotify's bundled CEF/Chromium can't init native Wayland here and falls
    # back to XWayland, where it would blur at the fractional 1.33 scale. With
    # Hyprland's force_zero_scaling, tell Spotify to render its UI at the monitor
    # scale itself so it draws crisp at native pixels instead of being upscaled.
    (symlinkJoin {
      name = "spotify-hidpi";
      paths = [ spotify ];
      nativeBuildInputs = [ makeBinaryWrapper ];
      postBuild = ''
        wrapProgram $out/bin/spotify \
          --add-flags "--force-device-scale-factor=1.33"
      '';
    })
    #vnc
    tigervnc

    # Audio control panel. Floats centered via Hyprland window rules.
    pavucontrol

    # Hyprland desktop: shell + a terminal (Hyprland's default keybind uses kitty)
    inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default
    kitty
  ];


   # Make Electron/Chromium apps (Chrome, VSCode, Spotify, Antigravity) render
   # natively on Wayland instead of XWayland. Also set inside Hyprland's Lua
   # env; setting it here too guarantees it for processes spawned outside the
   # Hyprland exec chain (e.g. systemd user services).
   environment.sessionVariables = {
     NIXOS_OZONE_WL = "1";
     # Hybrid graphics default: regular desktop apps should use the AMD iGPU's
     # Mesa VA-API driver. Use `nvidia-offload <app>` for explicit dGPU runs.
     LIBVA_DRIVER_NAME = "radeonsi";
     NH_FLAKE = "/home/deepak/nixos";
     NH_OS_FLAKE = "/home/deepak/nixos";
   };

   # Override the XDG applications menu with a minimal one so KDE/Dolphin
   # resolves the configured default handler (Loupe for images) instead of
   # popping the "open with" picker on double-click under the Hyprland
   # (non-Plasma) session. See modules/dolphin.menu for the why.
   environment.etc."xdg/menus/applications.menu".source = ./modules/dolphin.menu;

   programs.fuse.userAllowOther = true;

   programs.nh = {
     enable = true;
     clean.enable = true;
     clean.extraArgs = "--keep-since 4d --keep 3";
     flake = "/home/deepak/nixos";
   };

   programs.nix-ld.enable = true;
   programs.nix-ld.libraries = with pkgs; [
    # Add common libraries extensions need (Claude Code needs basic glibc/gcc stuff)
    stdenv.cc.cc
    openssl
    zlib
  ];
  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  # Enable the OpenSSH daemon.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      LogLevel = "VERBOSE";
    };
  };

  # Don't suspend when the lid is closed, so SSH (and Docker containers)
  # stay reachable over LAN with the laptop closed. Applies both on battery
  # and on AC.
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
  };

  # Tailscale: private mesh VPN between your own devices. No public exposure —
  # only devices you log into the same tailnet can reach this laptop.
  services.tailscale.enable = true;

  # code-server: browser-based VS Code, reachable from any device on the
  # tailnet at https://nixos.<tailnet>.ts.net (via `tailscale serve` ->
  # 127.0.0.1:4444). auth=none is acceptable because only tailnet-
  # authenticated devices can reach it; it is never on the LAN or public
  # internet.
  #
  # This is run as a hand-written *user* unit at
  # ~/.config/systemd/user/code-server.service (config in
  # ~/.config/code-server/config.yaml: bind-addr 127.0.0.1:4444, auth none),
  # NOT via services.code-server. The NixOS module ran a second instance
  # that crash-looped on EADDRINUSE fighting the user unit for :4444, so it
  # is disabled here. If you ever switch back to the module, first stop and
  # remove the user unit.
  services.code-server.enable = false;

  # Avahi/mDNS: lets AirPlay clients (e.g. macOS screen mirroring via UxPlay)
  # discover this machine on the local network.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    publish = {
      enable = true;
      userServices = true;
    };
  };

  # Open ports in the firewall.
  # networking.firewall.allowedTCPPorts = [ ... ];
  networking.firewall.allowedUDPPorts = [
    41641 # Tailscale direct connections
    5353  # mDNS (Avahi/AirPlay discovery)
    6362  # UxPlay AirPlay data
  ];
  networking.firewall.allowedTCPPorts = [
    7000 7001 7100 # UxPlay AirPlay/RAOP ports
    24800          # Deskflow server
  ];
  # wlo1 (Wi-Fi) is trusted so AirPlay (UxPlay) works on the home network
  # without enumerating dynamic ports.
  networking.firewall.trustedInterfaces = [ "tailscale0" "wlo1" ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "26.05"; # Did you read the comment?
  #env switch
  environment.shellAliases = {
    nixos-switch = "sudo nixos-rebuild switch --flake /home/deepak/nixos#nixos";

    # Portainer: Docker GUI at http://localhost:9000 (runs only when started).
    # First run creates the container; later runs just start the existing one.
    portainer-up = "docker start portainer 2>/dev/null || docker run -d -p 9000:9000 --name portainer --restart=no -v /var/run/docker.sock:/var/run/docker.sock -v portainer_data:/data portainer/portainer-ce:latest";
    portainer-down = "docker stop portainer";
  };
}
