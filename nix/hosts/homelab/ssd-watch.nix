{ config, pkgs, ... }:
let
  user = config.variables.global.username;
  logFile = "${config.users.users.${user}.home}/ssd-watch.log";
  disk = "/dev/disk/by-id/ata-SPCC_Solid_State_Disk_11EF07271A2700032061";
  events = builtins.concatStringsSep "|" [
    "usb 2-2"
    "USB disconnect"
    "error -71"
    "DISK04"
    ":0:0:3"
    "I/O error"
    "EXT4-fs"
    "[Uu]ndervoltage"
    "usb-storage"
    "srv\\.mount"
    "(Mounted|Unmounting|Unmounted) /srv$"
    "label-hot"
    "hot: "
  ];

  snapshot = pkgs.writeShellApplication {
    name = "ssd-watch-snapshot";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      gnugrep
      smartmontools
      util-linux
    ];
    excludeShellChecks = [
      "SC1090"
      "SC2016"
    ];
    text = ''
      state=/var/lib/ssd-watch/last
      now=$(date -Iseconds)

      undervolt=$(cat /sys/devices/platform/soc/soc:firmware/raspberrypi-hwmon/hwmon/hwmon*/in0_lcrit_alarm 2>/dev/null || echo "?")
      mounted=$(findmnt -no SOURCE /srv || echo no)

      if [ ! -e ${disk} ]; then
        line="present=no mounted=$mounted undervolt=$undervolt"
        echo "$now SNAP $line" >> ${logFile}
        echo "$now ALERT SSD missing from the enclosure" >> ${logFile}
        rm -f "$state"
        exit 0
      fi

      dev=$(basename "$(readlink -f ${disk})")
      read -r reads _ _ _ writes _ < /sys/block/"$dev"/stat
      smart=$(smartctl -d sat -A -l devstat -l sataphy ${disk} || true)
      field() { awk "$1" <<< "$smart"; }
      cycles=$(field '$2=="Power_Cycle_Count"{print $10}')
      unsafe=$(field '$2=="Power-Off_Retract_Count"{print $10}')
      resets=$(field '/Number of Hardware Resets/{print $4}')
      links=$(field '$1=="0x0009"{print $3}')
      uncorr=$(field '/Number of Reported Uncorrectable Errors/{print $4}')
      temp=$(field '$2=="Temperature_Celsius"{print $10}')

      echo "$now SNAP present=yes dev=$dev mounted=$mounted reads=$reads writes=$writes power_cycles=$cycles unsafe_shutdowns=$unsafe hw_resets=$resets link_drops=$links uncorrectable=$uncorr temp=$temp undervolt=$undervolt" >> ${logFile}

      prev_reads="" prev_writes=""
      if [ -f "$state" ]; then
        . "$state"
        changes=""
        for k in cycles unsafe resets links uncorr; do
          old="prev_$k"
          if [ -n "''${!old:-}" ] && [ -n "''${!k}" ] && [ "''${!k}" != "''${!old}" ]; then
            changes="$changes $k:''${!old}->''${!k}"
          fi
        done
        if [ -n "$prev_reads" ] && [ "$reads" = "$prev_reads" ] && [ "$writes" = "$prev_writes" ]; then
          changes="$changes idle"
        fi
        [ -n "$changes" ] && echo "$now CHANGE$changes" >> ${logFile}
      fi

      cat > "$state" <<EOF
      prev_cycles=$cycles
      prev_unsafe=$unsafe
      prev_resets=$resets
      prev_links=$links
      prev_uncorr=$uncorr
      prev_reads=$reads
      prev_writes=$writes
      EOF
    '';
  };
in
{
  systemd.tmpfiles.rules = [ "f ${logFile} 0644 ${user} users -" ];

  systemd.services.ssd-watch-events = {
    description = "Log kernel and mount events for the hot SSD";
    wantedBy = [ "multi-user.target" ];
    path = with pkgs; [
      systemd
      gnugrep
    ];
    script = ''
      echo "$(date -Iseconds) START event logger" >> ${logFile}
      journalctl -f -n 0 -o short-iso \
        | grep --line-buffered -E '${events}' \
        | grep --line-buffered -v ssd-watch \
        | while IFS= read -r line; do echo "EVENT $line" >> ${logFile}; done
    '';
    serviceConfig.Restart = "always";
  };

  systemd.services.ssd-watch-snapshot = {
    description = "Record SMART counters and state of the hot SSD";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${snapshot}/bin/ssd-watch-snapshot";
      StateDirectory = "ssd-watch";
    };
  };

  systemd.timers.ssd-watch-snapshot = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "10min";
    };
  };
}
