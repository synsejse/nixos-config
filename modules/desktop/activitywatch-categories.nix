{ lib }:

let
  category = path: regex: {
    name = lib.splitString "/" path;
    rule =
      if regex == null then
        { type = "none"; }
      else
        {
          type = "regex";
          select_keys = [ "app" ];
          ignore_case = true;
          inherit regex;
        };
  };
  colored =
    color: path: regex:
    (category path regex) // { data = { inherit color; }; };
in
lib.imap0 (id: entry: entry // { inherit id; }) [
  (
    (category "Work" "libreoffice|onlyoffice|owncloud|basecamp|figma|notion|linear|jira")
    // {
      data = {
        color = "#0F0";
        score = 10;
      };
    }
  )
  (category "Work/Programming" "^(org[.]kde[.](kate|kwrite)|jetbrains-.*|rgitui(-settings)?|code|code-oss|android-studio)$")
  (category "Work/Programming/T3 Code" "^(com[.]t3tools[.]T3Code|t3code)$")
  (category "Work/Programming/Zed" "^dev[.]zed[.]Zed$")
  (category "Work/Programming/Terminal" "^(com[.]mitchellh[.]ghostty|org[.]kde[.]konsole|Alacritty|kitty)$")
  (category "Work/Programming/ActivityWatch" "ActivityWatch|^aw-")
  (category "Work/AI" "ChatGPT|Claude|Anthropic|Perplexity|ai[.]elementlabs[.]lmstudio|com[.]jeffser[.]Alpaca")
  (category "Work/SysAdmin" "virt-manager|virt-viewer|Pangolin-client|GParted")
  (category "Work/Image" "GIMP|Inkscape|krita|ai[.]storyteller[.]photocraft")
  (category "Work/Video" "Kdenlive|com[.]obsproject[.]Studio")
  (category "Work/Audio" "Audacity")
  (category "Work/3D" "Blender")

  (colored "#F33" "Media" null)
  (colored "#F80" "Media/Games" (
    "^steam(_proton|_app_.*)?$|^Minecraft|com[.]mojang[.]minecraft|mocktail|^osu!$|EpicGamesLauncher"
    + "|heroicgameslauncher|prismlauncher|wivrn|RimWorld|dontstarve_steam_x64|^larp[.]exe$|ProtonPlus"
  ))
  (colored "#F33" "Media/Video" "Plex|VLC|^mpv$|Twitch|Netflix")
  (colored "#FCC400" "Media/Social Media" "reddit|Facebook|Twitter|Instagram|devRant|TikTok|Bluesky")
  (colored "#A8FC00" "Media/Music" "SimpMusic|Spotify|Deezer|youtube-music|SoundCloud")

  (colored "#9FF" "Comms" null)
  (category "Comms/IM" "Discord|Messenger|Telegram|Signal|WhatsApp|Rambox|Slack|^Riot$|^Element$|Nheko|NeoChat|Mattermost")
  (category "Comms/Video Conferencing" "zoom|microsoft[.-]teams")
  (category "Comms/Email" "Thunderbird|mutt|alpine|Proton Mail")

  (colored "#8899AA" "System" (
    "^org[.]kde[.](plasmashell|dolphin|spectacle|gwenview|ark|okular|kamoso|drkonqi|polkit|kiod|discover|kwin[.]killer)"
    + "|^org[.]freedesktop[.]impl[.]portal|^plasmashell$|^kwin_wayland$|^systemsettings$|^chrome-[a-p]{32}-Default$"
    + "|easyeffects|gearlever|Bazaar|razerr_rs|linuxblaster-control|missioncenter|^ardia-(settings|import)$"
    + "|[.]LACT$|OpenTabletDriver|^krunner$|scrcpy|qBittorrent|usebottles|artcraft-launcher"
  ))
  (colored "#CCC" "Uncategorized" null)
  (category "General Browsing" "^(ardia|google-chrome|chrome|chromium|org[.]chromium[.]Chromium|firefox|org[.]mozilla[.]firefox)$")
]
