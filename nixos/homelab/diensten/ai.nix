# AI: LiteLLM (llm.<domein>) = OpenAI-compatibele gateway naar OpenRouter e.a.; API met de master key,
# beheer-UI (/ui) daarnaast achter Authelia (homelab_admins). Open WebUI (ai.<domein>) = chat-UI via LiteLLM,
# inloggen via Authelia-OIDC (homelab_admins = Open WebUI-admin).
# OpenRouter-sleutel: geheimen/homelab.yaml → litellm/openrouter (zie docs/UITROL.md).
{ config, lib, ... }:
let
  cfg = config.homelab;
  ll = cfg.diensten.litellm;
  ow = cfg.diensten.open-webui;
  ph = config.sops.placeholder;
in
{
  config = lib.mkMerge [
    {
      homelab.diensten.litellm = {
        enable = lib.mkDefault cfg.standaardDiensten;
        sub = "llm";
        poort = 4000;
        auth = "forward";
        forwardPaden = [ "/ui*" ];
        groep = "homelab_admins";
        tegel = { titel = "LLM-gateway"; icoon = "si:openai"; };
      };
      homelab.diensten.open-webui = {
        enable = lib.mkDefault (cfg.standaardDiensten && ll.enable);
        sub = "ai";
        poort = 8085;
        auth = "oidc";
        oidc.redirectPaden = [ "/oauth/oidc/callback" ];
        paden = [ "/var/lib/private/open-webui" ];
        tegel = { titel = "AI-chat"; icoon = "si:ollama"; };
      };
    }
    (lib.mkIf (cfg.enable && ll.enable) {
      sops.secrets."litellm/master" = { };
      sops.secrets."litellm/openrouter" = { };
      sops.templates."litellm.env" = {
        content = ''
          LITELLM_MASTER_KEY=sk-${ph."litellm/master"}
          OPENROUTER_API_KEY=${ph."litellm/openrouter"}
        '';
        restartUnits = [ "litellm.service" ];
      };
      services.litellm = {
        enable = true;
        host = "127.0.0.1";
        port = ll.poort;
        environmentFile = config.sops.templates."litellm.env".path;
        settings = {
          model_list = [{
            model_name = "openrouter/*";
            litellm_params = { model = "openrouter/*"; api_key = "os.environ/OPENROUTER_API_KEY"; };
          }];
          general_settings.master_key = "os.environ/LITELLM_MASTER_KEY";
          litellm_settings.drop_params = true;
        };
      };
    })
    (lib.mkIf (cfg.enable && ow.enable) {
      sops.secrets."open-webui/sleutel" = { };
      sops.templates."open-webui.env" = {
        content = ''
          WEBUI_SECRET_KEY=${ph."open-webui/sleutel"}
          OAUTH_CLIENT_SECRET=${ph."authelia/oidc/open-webui"}
          OPENAI_API_KEY=sk-${ph."litellm/master"}
        '';
        restartUnits = [ "open-webui.service" ];
      };
      services.open-webui = {
        enable = true;
        host = "127.0.0.1";
        port = ow.poort;
        environmentFile = config.sops.templates."open-webui.env".path;
        environment = {
          WEBUI_URL = "https://${builtins.head cfg.actief.open-webui.hosts}";
          OPENAI_API_BASE_URL = "http://127.0.0.1:${toString ll.poort}/v1";
          ENABLE_OLLAMA_API = "False";
          ENABLE_LOGIN_FORM = "False";
          ENABLE_SIGNUP = "False";
          ENABLE_OAUTH_SIGNUP = "True";
          OAUTH_MERGE_ACCOUNTS_BY_EMAIL = "False";
          OAUTH_PROVIDER_NAME = "Authelia";
          OAUTH_CLIENT_ID = "open-webui";
          OPENID_PROVIDER_URL = "https://auth.${cfg.domein}/.well-known/openid-configuration";
          OAUTH_SCOPES = "openid email profile groups";
          ENABLE_OAUTH_ROLE_MANAGEMENT = "True";
          OAUTH_ROLES_CLAIM = "groups";
          OAUTH_ALLOWED_ROLES = "homelab_users,homelab_admins";
          OAUTH_ADMIN_ROLES = "homelab_admins";
          ANONYMIZED_TELEMETRY = "False";
          DO_NOT_TRACK = "True";
          SCARF_NO_ANALYTICS = "True";
        };
      };
    })
  ];
}
