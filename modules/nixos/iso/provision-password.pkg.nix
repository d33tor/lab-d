# used to provision a password for a user-facing machine.
# common use case is during a genesis node setup on a new
# machine network. This script should be run during ISO
# setup.
{ pkgs }: pkgs.writeShellApplication {
  name = "provision-password";

  runtimeInputs = with pkgs; [
    coreutils
    mkpasswd
    sops
  ];

  text = ''
    if [[ "$EUID" -ne 0 ]]; then
      echo "Run this script with sudo" >&2
      exit 1
    fi

    if [[ "$#" -ne 1 ]]; then
      echo "Usage: provision-password HOST" >&2
      exit 1
    fi

    HOST="$1"

    REPO=/mnt/home/d33tor/lab-d
    AGE_KEY=/mnt/persist/var/lib/sops-nix/key.txt
    SECRET_FILE="secrets/$HOST/$HOST.yaml"

    cd "$REPO" || exit 1

    if [[ ! -f .sops.yaml || ! -f "$AGE_KEY" || -L "$AGE_KEY" ]]; then
      echo "Run the repository and SOPS setup first" >&2
      exit 1
    fi

    # Never overwrite an existing file: it may contain other secrets
    if [[ -e "$SECRET_FILE" || -L "$SECRET_FILE" ]]; then
      echo "Secret file already exists: $SECRET_FILE" >&2
      echo "Use sops edit to update it without removing other secrets." >&2
      exit 1
    fi

    set +x
    PASSWORD=""
    CONFIRM=""
    HASH=""
    TEMP_FILE=""
    trap 'unset PASSWORD CONFIRM HASH; rm -f "$TEMP_FILE"' EXIT

    while true; do
      read -r -s -p "New user password for $HOST: " PASSWORD
      printf '\n'
      read -r -s -p "Confirm password: " CONFIRM
      printf '\n'

      if [[ -z "$PASSWORD" ]]; then
        echo "Password must not be empty." >&2
      elif [[ "$PASSWORD" != "$CONFIRM" ]]; then
        echo "Passwords do not match. Try again." >&2
      else
        break
      fi
    done

    HASH=$(printf '%s\n' "$PASSWORD" |
      mkpasswd --method=yescrypt --stdin)
    unset PASSWORD CONFIRM

    umask 077
    mkdir -p "secrets/$HOST"
    TEMP_FILE=$(mktemp "secrets/$HOST/.password.XXXXXX")

    printf "user_password_hash: '%s'\n" "$HASH" |
      SOPS_AGE_KEY_FILE="$AGE_KEY" sops encrypt \
        --filename-override "$SECRET_FILE" \
        --input-type yaml \
        --output-type yaml \
        /dev/stdin > "$TEMP_FILE"
    unset HASH

    # Verify that the provisioned machine identity can decrypt the result.
    SOPS_AGE_KEY_FILE="$AGE_KEY" sops decrypt \
      --input-type yaml \
      --output-type yaml \
      "$TEMP_FILE" >/dev/null

    # Publish without overwriting a file created while we were prompting.
    ln "$TEMP_FILE" "$SECRET_FILE"
    rm -f "$TEMP_FILE"
    TEMP_FILE=""

    echo "Created encrypted password secret: $REPO/$SECRET_FILE"
    echo "Stage it before installing:"
    echo "  git -C $REPO add .sops.yaml $SECRET_FILE"
    echo "Ensure configuration sops.secrets.user_password_hash.neededForUsers = true; exists"
    echo "and point the intended user's hashedPasswordFile at that secret."
  '';
}
