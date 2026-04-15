module Fastlane
  module Actions
    class WhatapUploadDsymAction < Action
      def self.run(params)
        script = params[:script_path] || File.expand_path("../../../whatap-dsym-upload.sh", __FILE__)
        UI.user_error!("스크립트를 찾을 수 없음: #{script}") unless File.exist?(script)

        args = ["bash", script, "--force"]
        args += ["--api-url",     params[:api_url]]     if params[:api_url]
        args += ["--pcode",       params[:pcode].to_s]  if params[:pcode]
        args += ["--api-token",   params[:api_token]]   if params[:api_token]
        args += ["--app-version", params[:app_version]] if params[:app_version]
        args += ["--dsym-path",   params[:dsym_path]]   if params[:dsym_path]
        args << "--verbose" if params[:verbose]

        UI.message("WhatAp dSYM 업로드: #{params[:dsym_path]}")
        sh(*args)
      end

      def self.description
        "Uploads an iOS dSYM to WhatAp"
      end

      def self.available_options
        [
          FastlaneCore::ConfigItem.new(key: :api_url,
            env_name: "WHATAP_API_URL",
            description: "WhatAp API base URL",
            optional: false),
          FastlaneCore::ConfigItem.new(key: :pcode,
            env_name: "WHATAP_PCODE",
            description: "WhatAp project code",
            optional: false),
          FastlaneCore::ConfigItem.new(key: :api_token,
            env_name: "WHATAP_API_TOKEN",
            description: "WhatAp API token",
            sensitive: true,
            optional: false),
          FastlaneCore::ConfigItem.new(key: :app_version,
            env_name: "WHATAP_APP_VERSION",
            description: "App version (MARKETING_VERSION)",
            optional: true),
          FastlaneCore::ConfigItem.new(key: :dsym_path,
            description: "Path to .dSYM directory or a .dSYM.zip",
            optional: true),
          FastlaneCore::ConfigItem.new(key: :script_path,
            description: "Override path to whatap-dsym-upload.sh",
            optional: true),
          FastlaneCore::ConfigItem.new(key: :verbose,
            description: "Verbose curl output",
            is_string: false,
            default_value: false)
        ]
      end

      def self.authors; ["WhatAp"]; end
      def self.is_supported?(platform); [:ios, :mac].include?(platform); end
    end
  end
end
