{
  description = "SimpleWebAuthn development environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
      in
      {
        devShells.default = pkgs.mkShell {
          buildInputs = with pkgs; [
            # Main runtime requirement
            deno

            # Node.js for NPM publishing workflow
            nodejs_20

            # Optional tools for development
            git
            gh # GitHub CLI for PR management
            cloudflared # Cloudflare tunnel for example project
            jq # JSON processor for tunnel automation

            # Coverage reporting tools (for HTML generation)
            lcov
            python3 # For serving HTML coverage reports
          ];

          shellHook = ''
            echo "🚀 SimpleWebAuthn development environment"
            echo "📦 Deno version: $(deno --version | head -n1)"
            echo "📦 Node.js version: $(node --version)"
            echo ""
            echo "Available commands:"
            echo "  make help              # Show all available make targets"
            echo "  make example           # Start example server locally"
            echo "  make example-tunnel    # Start example with Cloudflare tunnel"
            echo "  deno install           # Install dependencies"
            echo "  deno task test:browser # Test browser package"
            echo "  deno task test:server  # Test server package"
            echo ""
            echo "📖 See CLAUDE.md and 'make help' for more commands"
          '';

          # Environment variables
          DENO_INSTALL_ROOT = ".deno";
        };

        # Alternative shell for CI/minimal environments
        devShells.minimal = pkgs.mkShell {
          buildInputs = with pkgs; [
            deno
            nodejs_20
          ];
        };

        # Package for building/publishing
        packages.default = pkgs.stdenv.mkDerivation {
          name = "simplewebauthn";
          src = ./.;

          buildInputs = with pkgs; [ deno nodejs_20 ];

          buildPhase = ''
            export HOME=$TMPDIR
            deno install
            deno task codegen:types
            deno task build:browser
            deno task build:server
          '';

          installPhase = ''
            mkdir -p $out
            cp -r packages/browser/npm $out/browser-npm
            cp -r packages/server/npm $out/server-npm
          '';
        };
      });
}