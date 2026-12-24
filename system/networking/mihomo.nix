{
  pkgs,
  config,
  lib,
  ...
}: let
  inherit (builtins) readFile;
  inherit (config) sops;
  inherit (config.hostlib) mkFor hosts;
  inherit (lib) mkMerge;

  ph = sops.placeholder;

  mihomoConfig =
    generalConfig
    // {
      tun = tunConfig;
      dns = dnsConfig;

      proxy-providers = providersConfig;
      proxy-groups = groupsConfig;

      rules = rulesConfig;
      listeners = listenersConfig;
    };

  generalConfig = {
    mode = "rule";
    secret = ph."mihomo-secret";

    external-controller = "localhost:4343";
    allow-lan = false;

    find-process-mode = "always";
    log-level = "error";

    geo-auto-update = true;
    geo-update-interval = 24; # 24h
  };

  dnsConfig = {
    enable = true;

    listen = "0.0.0.0:1053";

    # DNS over HTTPS (DoH)
    nameserver = [
      "https://dns.google/dns-query"
      "https://cloudflare-dns.com/dns-query"
    ];

    # Unencrypted DNS
    #
    # Required to fetch DoH
    default-nameserver = [
      "8.8.8.8"
      "1.1.1.1"
    ];
  };

  tunConfig = {
    enable = true;
    stack = "system";
    strict-route = true;
    dns-hijack = [
      "any:53"
      "tcp://any:53"
    ];
  };

  providersConfig = {
    "💰🔗" = {
      type = "http";

      url = ph."mihomo-💰🔗-url";
      header.${ph."mihomo-💰🔗-header-name"} = [ph."mihomo-💰🔗-header-value"];

      health-check = {
        enable = true;
        url = testUrl;
        interval = 5; # 5s
        timeout = 500; # 0.5s
        lazy = false;
        expected-status = 204; # 204 No Content
      };

      override = {
        tls = true;
        udp = true;
        ech-options.enable = true;
      };
    };

    "my" = {
      type = "file";
      path = sops.secrets."mihomo-proxies".path;
      health-check = {
        enable = true;
        url = testUrl;
        interval = 5; # 5s
        timeout = 500; # 0.5s
        lazy = false;
        expected-status = 204; # 204 No Content
      };
    };
  };

  groupsConfig = [
    {
      name = "Select";
      type = "select";
      url = testUrl;
      use = ["💰🔗" "my"];
    }
    {
      name = "Balance";
      type = "load-balance";
      url = testUrl;
      use = ["💰🔗" "my"];
    }
    {
      name = "Fastest";
      type = "url-test";
      url = testUrl;
      interval = 5; # 5s
      tolerance = 50;
      use = ["💰🔗" "my"];
    }
    {
      name = "Entry";
      type = "select";
      proxies = [
        "Select"
        "Balance"
        "Fastest"
        "DIRECT"
      ];
    }
  ];

  rulesConfig = [
    ph."mihomo-rules"

    # seeding don't work otherwise
    "PROCESS-PATH-REGEX,.*/\\.transmission-qt-wrapped,DIRECT"
    "DST-PORT,51413,DIRECT"

    "DOMAIN-SUFFIX,deepseek.com,DIRECT"

    "GEOSITE,github,DIRECT"

    "DOMAIN-SUFFIX,kant.ru,DIRECT"
    "GEOSITE,category-gov-ru,DIRECT"
    "GEOSITE,category-media-ru,DIRECT"
    "GEOSITE,category-ru,DIRECT"
    "GEOSITE,yandex,DIRECT"
    "GEOSITE,vk,DIRECT"
    "GEOSITE,ozon,DIRECT"

    "GEOSITE,telegram,Entry"
    "GEOSITE,google,Entry"
    "GEOSITE,youtube,Entry"

    "GEOIP,ru,DIRECT"

    "GEOIP,telegram,Entry"

    "MATCH,Entry" # or GLOBAL ?
  ];

  listenersConfig = [
    {
      name = "passthrough-listener";
      type = "http";
      port = "1111";
      proxy = "DIRECT";
      listen = "127.0.0.1";
    }
  ];

  # -------------------- Helpers --------------------

  toYaml = (pkgs.formats.yaml {}).generate;

  testUrl = "http://www.gstatic.com/generate_204";

  rawConfigFile = toYaml "mihomo-config-raw.yml" mihomoConfig;
in {
  services.mihomo = {
    enable = true;
    tunMode = true;
    processesInfo = true;
    webui = pkgs.metacubexd;
    configFile = sops.templates."mihomo-config.yml".path;
  };

  systemd.services.mihomo.serviceConfig.Environment = [
    "SAFE_PATHS=/run/secrets"
  ];

  sops = {
    secrets = {
      "mihomo-secret" = {
        sopsFile = ./mihomo.enc.yml;
        key = "secret";
      };
      "mihomo-💰🔗-url" = {
        sopsFile = ./mihomo.enc.yml;
        key = "provider/url";
      };
      "mihomo-💰🔗-header-name" = {
        sopsFile = ./mihomo.enc.yml;
        key = "provider/header/name";
      };
      "mihomo-💰🔗-header-value" = {
        sopsFile = ./mihomo.enc.yml;
        key = mkMerge [
          (mkFor hosts.pc "provider/header/value/pc")
          (mkFor hosts.laptop "provider/header/value/laptop")
        ];
      };
      "mihomo-rules" = {
        sopsFile = ./mihomo.enc.yml;
        key = "rules";
      };
      "mihomo-proxies" = {
        sopsFile = ./mihomo.enc.yml;
        key = "proxies";
        restartUnits = ["mihomo.service"];
      };
    };
    templates."mihomo-config.yml" = {
      content = readFile rawConfigFile;
      restartUnits = ["mihomo.service"];
    };
  };
}
