{ config, lib }:
let
  cfg = config.modules.services;
  qbittorrent = config.modules.services.caddy.hosts.qbittorrent or null;
in
{
  auth = {
    method = "Forms";
    required = "Enabled";
  };

  setupScript =
    {
      base,
      key,
      rootFolder,
      categoryField,
      category,
      apiVersion ? "v3",
      prepare ? "",
      rootFolderFields ? "{}",
    }:
    ''
      base=${base}
      key="${key}"
      wait_http "$base/ping"
      arr_auth "$base" "$key" ${apiVersion}
      ${prepare}
      arr_root_folder "$base" "$key" ${apiVersion} ${rootFolder} "${rootFolderFields}"
    ''
    + lib.optionalString (cfg.qbittorrent.enable && qbittorrent != null) ''
      arr_upsert "$base" "$key" /api/${apiVersion}/downloadclient QBittorrent qBittorrent "$(jq -n \
        --arg u "$ADMIN_USERNAME" --arg p "$ADMIN_PASSWORD" '{
          host: "${qbittorrent.host}",
          port: ${toString qbittorrent.port},
          useSsl: false,
          username: $u,
          password: $p,
          ${categoryField}: "${category}"
        }')"
    '';
}
