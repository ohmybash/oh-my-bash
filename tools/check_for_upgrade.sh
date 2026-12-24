#!/usr/bin/env bash

if [[ $_omb_upgrade_reload_bashrc ]]; then
  # We skip the upgrade check if it is attempted while reloading .bashrc after
  # upgrading OMB.
  return 0
fi

function _omb_upgrade_current_epoch {
  local sec=${EPOCHSECONDS-}
  [[ $sec ]] || printf -v sec '%(%s)T' -1 2>/dev/null || sec=$(command date +%s)
  echo $((sec / 60 / 60 / 24))
}

function _omb_upgrade_update_timestamp {
  echo "LAST_EPOCH=$(_omb_upgrade_current_epoch)" >| ~/.osh-update
}

function _omb_upgrade_check {
  if [[ ! -f ~/.osh-update ]]; then
    # create ~/.osh-update
    _omb_upgrade_update_timestamp
    return 0
  fi

  local LAST_EPOCH
  # shellcheck disable=SC1090
  . ~/.osh-update
  if [[ ! $LAST_EPOCH ]]; then
    _omb_upgrade_update_timestamp
    return 0
  fi

  # Default to the old behavior
  local epoch_expires=${UPDATE_OSH_DAYS:-13}
  local epoch_elapsed=$(($(_omb_upgrade_current_epoch) - LAST_EPOCH))
  if ((epoch_elapsed <= epoch_expires)); then
    return 0
  fi

  # update ~/.osh-update
  _omb_upgrade_update_timestamp
  if [[ $DISABLE_UPDATE_PROMPT == true ]] ||
       { read -rp '[Oh My Bash] Would you like to check for updates? [Y/n]: ' line &&
           [[ $line == Y* || $line == y* || ! $line ]]; }
  then
    source "$OSH"/tools/upgrade.sh
  fi
}

# Whether _omb_upgrade_check could have anything to do: a missing or unreadable
# timestamp gets (re)initialized, and an expired one triggers the update prompt.
function _omb_upgrade_due {
  [[ -f ~/.osh-update ]] || return 0
  local LAST_EPOCH
  # shellcheck disable=SC1090
  . ~/.osh-update
  [[ $LAST_EPOCH ]] || return 0
  local epoch_expires=${UPDATE_OSH_DAYS:-13}
  (($(_omb_upgrade_current_epoch) - LAST_EPOCH > epoch_expires))
}

# Cancel upgrade if the current user doesn't have write permissions for the
# oh-my-bash directory.
[[ -w $OSH ]] || return 0

# Cancel upgrade if git is unavailable on the system
type -P git &>/dev/null || return 0

# Only serialize shells that actually have an update check to run.  The common
# case (a recent timestamp) touches no lock at all.
if _omb_upgrade_due; then
  if type -P flock &>/dev/null; then
    # Serialize the update check between shells with flock.  The kernel
    # releases the lock when the process exits, so a killed shell can never
    # leave a stale lock behind.  If another shell already holds it, skip
    # silently: that shell is doing the check.
    if [[ -d $OSH/log/update.lock ]]; then
      # Stale lock directory left behind by older versions of this script.
      command rmdir "$OSH"/log/update.lock 2>/dev/null
    fi
    if [[ ! -d $OSH/log/update.lock ]] &&
         { exec 9>"$OSH/log/update.lock"; } 2>/dev/null; then
      if command flock -n 9; then
        _omb_upgrade_check
        command flock -u 9
      fi
      exec 9>&-
    fi
  else
    if [[ -f $OSH/log/update.lock ]]; then
      # Plain lock file left by the flock-based path.  No flock-based shell
      # can be holding it, since flock itself is unavailable here.
      command rm -f "$OSH"/log/update.lock
    fi
    if command mkdir "$OSH/log/update.lock" 2>/dev/null; then
      trap 'command rmdir "$OSH"/log/update.lock 2>/dev/null' EXIT HUP INT TERM
      _omb_upgrade_check
      command rmdir "$OSH"/log/update.lock
      trap - EXIT HUP INT TERM
    else
      printf '%s\n' \
        'oh-my-bash/check_for_upgrade: Failed to get a lock.  Please make sure that no' \
        'other process is trying to update Oh My Bash and remove the lock directory' \
        'with: rmdir "'"$OSH"'/log/update.lock"' >&2
    fi
  fi
fi
