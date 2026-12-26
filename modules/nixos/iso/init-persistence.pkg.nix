# Prepare persistent targets for the host's environment.etc and tmpfiles links.
# Fresh installs only: do not copy the live ISO's identity or mutable NM state.
{ pkgs }: pkgs.writeShellApplication {
  name = "init-persistence";

  runtimeInputs = with pkgs; [
    coreutils
    systemd
    util-linux
  ];

  text = ''
    if [[ "$EUID" -ne 0 ]]; then
      echo "Run this command with sudo." >&2
      exit 1
    fi

    COPY_PROFILES=false
    if [[ "$#" -eq 1 && "$1" == --copy-network-profiles ]]; then
      COPY_PROFILES=true
    elif [[ "$#" -ne 0 ]]; then
      echo "Usage: init-persistence [--copy-network-profiles]" >&2
      exit 1
    fi

    if ! mountpoint -q /mnt || ! mountpoint -q /mnt/persist; then
      echo "Mount the target root at /mnt and its persistent subvolume at /mnt/persist first." >&2
      exit 1
    fi

    PERSIST=/mnt/persist
    MACHINE_ID="$PERSIST/etc/machine-id"
    CONNECTIONS="$PERSIST/etc/NetworkManager/system-connections"
    TEMP_FILE=""
    trap 'rm -f "$TEMP_FILE"' EXIT
    umask 077

    install -d -m 0755 "$PERSIST/etc" "$PERSIST/var" "$PERSIST/var/lib"
    install -d -m 0700 \
      "$PERSIST/etc/NetworkManager" \
      "$CONNECTIONS" \
      "$PERSIST/var/lib/NetworkManager"

    if [[ -e "$MACHINE_ID" || -L "$MACHINE_ID" ]]; then
      if [[ ! -f "$MACHINE_ID" || -L "$MACHINE_ID" ]]; then
        echo "Expected a regular persistent machine-id file: $MACHINE_ID" >&2
        exit 1
      fi

      ID=$(< "$MACHINE_ID")
      if [[ ! "$ID" =~ ^[0-9a-f]{32}$ || "$ID" == 00000000000000000000000000000000 ]]; then
        echo "Existing persistent machine-id is invalid; inspect it manually." >&2
        exit 1
      fi
      echo "Preserving the existing persistent machine ID."
    else
      TEMP_FILE=$(mktemp "$PERSIST/etc/.machine-id.XXXXXX")
      systemd-id128 new > "$TEMP_FILE"
      chmod 0444 "$TEMP_FILE"
      # Publish without overwriting a file created concurrently.
      ln "$TEMP_FILE" "$MACHINE_ID"
      rm -f "$TEMP_FILE"
      TEMP_FILE=""
      echo "Generated a new persistent machine ID, independent of the ISO."
    fi

    chown root:root "$MACHINE_ID"
    chmod 0444 "$MACHINE_ID"

    if [[ "$COPY_PROFILES" == true ]]; then
      shopt -s nullglob dotglob
      PROFILES=(/etc/NetworkManager/system-connections/*)

      # Check every destination before starting the copy.
      for profile in "''${PROFILES[@]}"; do
        if [[ ! -f "$profile" || -L "$profile" ]]; then
          echo "Refusing a non-regular source profile: $profile" >&2
          exit 1
        fi
        destination="$CONNECTIONS/$(basename "$profile")"
        if [[ -e "$destination" || -L "$destination" ]]; then
          echo "Profile already exists; refusing to overwrite: $destination" >&2
          exit 1
        fi
      done

      if [[ "''${#PROFILES[@]}" -eq 0 ]]; then
        echo "No saved NetworkManager profiles were found on the ISO."
      else
        echo "Copying ''${#PROFILES[@]} saved network profiles, including any stored credentials."
        for profile in "''${PROFILES[@]}"; do
          destination="$CONNECTIONS/$(basename "$profile")"
          TEMP_FILE=$(mktemp "$CONNECTIONS/.profile.XXXXXX")
          install -m 0600 -o root -g root "$profile" "$TEMP_FILE"
          ln "$TEMP_FILE" "$destination"
          rm -f "$TEMP_FILE"
          TEMP_FILE=""
        done
      fi
    fi

    # Do not create empty secret_key, seen-bssids, or timestamps files.
    # Their persistent parent now exists; the host's tmpfiles rules provide
    # the links and NetworkManager creates its own state after boot.
    echo "Persistent targets are ready; no host symlink rules were changed."
    echo "The ISO's machine ID and mutable NetworkManager state were not copied."
    echo "Profiles using external certificates or keys need those files provisioned separately."
    echo "Continue with password provisioning and nixos-install before rebooting."
  '';
}
