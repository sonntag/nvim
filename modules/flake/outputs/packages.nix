{inputs, ...}: {
  perSystem = {
    config,
    self',
    inputs',
    pkgs,
    ...
  }: let
    # Build Luna grammar as a plugin with parser and queries
    tree-sitter-luna-plugin = pkgs.stdenv.mkDerivation {
      pname = "tree-sitter-luna-plugin";
      version = "0.1.0";
      src = inputs.tree-sitter-luna;
      nativeBuildInputs = [pkgs.nodejs pkgs.tree-sitter];
      buildPhase = ''
        runHook preBuild
        tree-sitter generate
        $CC -shared -fPIC -o luna.so src/parser.c -I src
        runHook postBuild
      '';
      installPhase = ''
        runHook preInstall
        mkdir -p $out/parser $out/queries
        cp luna.so $out/parser/luna.so
        cp -r queries/luna $out/queries/
        runHook postInstall
      '';
    };

    # nixpkgs' `nvim-treesitter.withAllGrammars` creates one
    # `nvim-treesitter-queries-<lang>` derivation per language (~300). They use
    # runCommandLocal (allowSubstitutes = false), so every nvim-treesitter bump
    # in nixpkgs rebuilds all of them locally. Instead, take the compiled grammar
    # plugins (substituted from cache.nixos.org) and expose every query directory
    # through a single local derivation. mnw merges anything flagged
    # isTreesitterGrammar / isTreesitterQuery into one start plugin.
    nvim-treesitter-all-queries =
      pkgs.runCommandLocal "nvim-treesitter-all-queries" {
        passthru.isTreesitterQuery = true;
      } ''
        mkdir -p "$out/queries"
        for dir in ${pkgs.vimPlugins.nvim-treesitter}/runtime/queries/*; do
          ln -s "$dir" "$out/queries/"
        done
      '';
  in {
    sonntag = {
      # Grammars and queries go in start: mnw merges them into a single
      # start plugin regardless, and grammar->grammar dependencies (e.g.
      # tsx -> typescript) are always placed in start, so listing them as opt
      # would define them in both places.
      startPlugins = with pkgs.vimPlugins;
        [
          lz-n
          tree-sitter-luna-plugin
          nvim-treesitter-all-queries
        ]
        ++ builtins.attrValues nvim-treesitter.grammarPlugins;

      optPlugins = with pkgs.vimPlugins;
        [
          blink-cmp
          # inputs.fff-nvim.packages.${system}.fff-nvim
          nvim-treesitter
        ]
        ++ inputs.mnw.lib.npinsToPlugins pkgs ../../../plugins.json;
    };

    packages = let
      commonArgs = {
        appName = "nvim-sonntag";

        extraBinPath = with pkgs; [
          alejandra
          copilot-language-server
          fd
          imagemagick
          mdformat
          marksman
          nixd
          prettierd
          ripgrep
          typescript-language-server
        ];

        extraLuaPackages = ps: [
          ps.magick
        ];

        initLua = builtins.readFile ../../../init.lua;

        plugins = {
          dev.config = {
            pure = ../../../nvim;
            impure = "/' .. vim.uv.cwd()  .. '/nvim";
          };

          start = config.sonntag.startPlugins;
          opt = config.sonntag.optPlugins;
        };
      };
    in {
      default = self'.packages.stable;

      nightly = inputs.mnw.lib.wrap {inherit pkgs;} (
        commonArgs // {inherit (inputs'.neovim-nightly-overlay.packages) neovim;}
      );

      stable = inputs.mnw.lib.wrap {inherit pkgs;} commonArgs;
    };
  };
}
