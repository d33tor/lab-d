{ pkgs }: pkgs.writeShellApplication {
  name = "lab-d-dualboot-install";

  runtimeInputs = with pkgs; [
    btrfs-progs
    coreutils
    cryptsetup
    git
    nix
    nixos-install-tools
    systemd
    util-linux
    fzf
    gawk
    age
    sops
    yq-go

    (callPackage ../../btrfs/mnt-subvols.pkg.nix {})
  ];

  text = ''
    if [[ "$EUID" -ne 0 ]]; then
      echo "Run this command with sudo." >&2
      exit 1
    fi

    if [[ "$#" -ne 2 ]]; then
      echo "Usage: lab-d-dualboot-install DISK HOST" >&2
      echo "Example: lab-d-dualboot-install /dev/nvme0n1 ld-mob-01"
      exit 1
    fi

    DISK="$(readlink -f "$1")"
    HOST="$2"

    if [[ ! "$HOST" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
      echo "Invalid host name: $HOST" >&2
      exit 1
    fi

    if [[ ! -b "$DISK" ]]; then
      echo "Not a block device: $DISK" >&2
      exit 1
    fi

    if [[ "$(lsblk -dnro TYPE "$DISK")" != disk ]]; then
      echo "Select a whole disk, not a partition." >&2
      exit 1
    fi

    if mountpoint -q /mnt; then
      echo "/mnt is already mounted. Inspect and unmount it first." >&2
      exit 1
    fi

    if [[ ! -d /sys/firmware/efi ]]; then
      echo "Reboot the installer in UEFI mode." >&2
      exit 1
    fi

    # Normal permissions for filesystem preparation. mktemp still creates
    # a private (0700) directory for the temporary key.
    umask 022
    WORK="$(mktemp -d /run/lab-d-dualboot-install.XXXXXX)"
    KEY="$WORK/root.key"
    SOPS_EDIT=""
    SOPS_TEMPLATE=""

    cleanup() {
      rm -f "$KEY" "$SOPS_EDIT" "$SOPS_TEMPLATE"
    }
    trap cleanup EXIT

    # Restrict the key file to 0600 without affecting subsequent commands.
    (
      umask 077
      head -c 64 /dev/urandom > "$KEY"
    )

    echo "======================="
    echo "Current disk layout:   "
    echo "======================="
    lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL,MOUNTPOINTS "$DISK"

    echo "Proposed repart changes:"
    systemd-repart \
      --definitions=/etc/lab-d-dualboot-repart.d \
      --key-file="$KEY" \
      --dry-run=yes \
      "$DISK"

    echo "This script does not delete old Linux partitions."
    read -r -p "Type the full target disk path to apply: " CONFIRM_DISK

    if [[ "$CONFIRM_DISK" != "$DISK" ]]; then
      echo "Cancelled."
      exit 1
    fi

    systemd-repart \
      --definitions=/etc/lab-d-dualboot-repart.d \
      --key-file="$KEY" \
      --dry-run=no \
      "$DISK"

    udevadm settle

    echo
    lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL,MOUNTPOINTS "$DISK"
    echo

    echo "=========================================="
    echo "Select the newly created Linux partitions."
    echo "=========================================="

    select_partition() {
      local prompt="$1"
      local fstype="$2"
      local label="$3"

      lsblk -nrpo NAME,SIZE,FSTYPE,PARTLABEL,TYPE "$DISK" |
        awk -v fs="$fstype" -v label="$label" \
          '$NF == "part" && $3 == fs && $4 == label' |
        fzf \
          --prompt="$prompt: " \
          --height=40% \
          --reverse \
          --border \
          --no-multi |
        awk '{print $1}'
    }

    ROOT=$(select_partition "Encrypted Linux root partition" "crypto_LUKS" "nixos") || exit 1
    ESP=$(select_partition "Linux EFI partition" "vfat" "nixos-esp") || exit 1

    if [[ ! -b "$ROOT" || ! -b "$ESP" ]]; then
      echo "Invalid partition selection."
      exit 1
    fi

    if [[ "$ROOT" == "$ESP" ]]; then
      echo "Root and EFI must be different partitions." >&2
      exit 1
    fi

    if [[ "$(blkid -s TYPE -o value "$ROOT")" != crypto_LUKS ]] ||
      [[ "$(blkid -s PARTLABEL -o value "$ROOT")" != nixos ]]; then
      echo "Root does not match the expected encrypted nixos partition." >&2
      exit 1
    fi

    if [[ "$(blkid -s TYPE -o value "$ESP")" != vfat ]] ||
      [[ "$(blkid -s PARTLABEL -o value "$ESP")" != nixos-esp ]]; then
      echo "EFI does not match the expected nixos-esp partition." >&2
      exit 1
    fi

    echo "==========================================="
    echo "Create the permanent disk-unlock passphrase."
    echo "==========================================="

    cryptsetup luksAddKey "$ROOT" --key-file "$KEY"

    echo "Verify that passphrase before continuing."
    cryptsetup open --test-passphrase "$ROOT"

    cryptsetup luksRemoveKey "$ROOT" "$KEY"
    rm -f "$KEY"

    cryptsetup open "$ROOT" enc

    echo "============================="
    echo "Mounting Linux filesystems..."
    echo "============================="

    mnt-subvols /dev/mapper/enc "$ESP"

    echo "Preparation complete. Filesystems are mounted at /mnt."

    # === PHASE 2 ==
    echo "========================="
    echo "Cloning lab repository..."
    echo "========================="

    REPO=/mnt/home/d33tor/lab-d
    REPO_URL=https://github.com/d33tor/lab-d.git

    if [[ -e "$REPO" ]]; then
      if [[ ! -d "$REPO/.git" ]]; then
        echo "Refusing to overwrite a non-Git directory: $REPO" >&2
        exit 1
      fi

      ORIGIN=$(git -C "$REPO" remote get-url origin)
      case "$ORIGIN" in
        https://github.com/d33tor/lab-d.git|git@github.com:d33tor/lab-d.git)
          ;;
        *)
          echo "Unexpected repository origin: $ORIGIN" >&2
          exit 1
          ;;
      esac

      echo "Reusing $REPO without pulling or resetting local changes"
    else
      mkdir -p /mnt/home/d33tor
      git clone "$REPO_URL" "$REPO"
    fi

    # === PHASE 3 ===
    echo "======================="
    echo "Configuring SOPS NIX..."
    echo "======================="
    KEY_DIR=/mnt/persist/var/lib/sops-nix
    AGE_KEY="$KEY_DIR/key.txt"

    install -d -m 0700 "$KEY_DIR"

    if [[ ! -e "$AGE_KEY" ]]; then
      # create age key
      (
        umask 077

        TMP_KEY=$(mktemp "$KEY_DIR/.key.XXXXXX")
        trap 'rm -f "$TMP_KEY"' EXIT

        age-keygen > "$TMP_KEY"
        mv "$TMP_KEY" "$AGE_KEY"

        trap - EXIT
      )
    fi

    if [[ ! -f "$AGE_KEY" || -L "$AGE_KEY" ]]; then
      echo "Expected a regular age identity file: $AGE_KEY" >&2
      exit 1
    fi

    chown root:root "$AGE_KEY"
    chmod 0600 "$AGE_KEY"

    RECIPIENT=$(age-keygen -y "$AGE_KEY")

    echo "Machine age recipient: $RECIPIENT"

    # Register this host's public recipient. This does not create passwords,
    # update existing encrypted files, or configure sops-nix in the target.
    SOPS_CONFIG="$REPO/.sops.yaml"
    export SOPS_ANCHOR="host_$HOST"
    export SOPS_HOST_RULE="^secrets/$HOST/.*[.](yaml|yml|json|env)$"
    export SOPS_RECIPIENT="$RECIPIENT"
    SOPS_TEMPLATE="$WORK/sops-template.yaml"
    export SOPS_TEMPLATE

    if [[ -L "$SOPS_CONFIG" ]]; then
      echo "Refusing to modify a symlink: $SOPS_CONFIG" >&2
      exit 1
    fi

    SOPS_EDIT=$(mktemp "$REPO/.sops.yaml.XXXXXX")

    cat > "$SOPS_TEMPLATE" <<EOF
    keys:
      - &$SOPS_ANCHOR $RECIPIENT
    creation_rules:
      - path_regex: '$SOPS_HOST_RULE'
        key_groups:
          - age:
              - *$SOPS_ANCHOR
    EOF

    # Add the machine's anchored public key and prepend its creation rule
    append_sops_host() {
      local config="$1"
      local template="$2"
      local edit="$3"

      cp -p "$config" "$edit"

      SOPS_TEMPLATE="$template" yq -i '
        .keys = (
          (.keys // []) + load(strenv(SOPS_TEMPLATE)).keys
        ) |
        .creation_rules = (
          load(strenv(SOPS_TEMPLATE)).creation_rules
          + (.creation_rules // [])
        ) |
        {"keys": .keys} + .
      ' "$edit"
    }

    if [[ ! -e "$SOPS_CONFIG" ]]; then
      cp "$SOPS_TEMPLATE" "$SOPS_EDIT"
    else
      MATCHES=$(yq '
        [.keys[]? | select(. == strenv(SOPS_RECIPIENT))] | length
      ' "$SOPS_CONFIG")

      if [[ "$MATCHES" -gt 0 ]]; then
        echo "Age recipient is already registered in $SOPS_CONFIG" >&2
        echo "Review and remove the existing registration manually before continuing" >&2
        exit 1
      fi

      ANCHOR_MATCHES=$(yq '
        [.keys[]? | select(anchor == strenv(SOPS_ANCHOR))] | length
      ' "$SOPS_CONFIG")

      if [[ "$ANCHOR_MATCHES" -gt 0 ]]; then
        echo "Host anchor already exists: $SOPS_ANCHOR" >&2
        exit 1
      fi

      append_sops_host "$SOPS_CONFIG" "$SOPS_TEMPLATE" "$SOPS_EDIT"

      echo "Added a first-priority host rule"
    fi

    yq 'explode(.)' "$SOPS_EDIT" >/dev/null
    mv "$SOPS_EDIT" "$SOPS_CONFIG"
    SOPS_EDIT=""

    mkdir -p "$REPO/secrets/$HOST"
    echo "Review changes: git -C $REPO diff -- .sops.yaml"
    echo "Use an authorized identity to run sops updatekeys for existing files."
  '';
}
