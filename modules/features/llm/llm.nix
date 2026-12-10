# Local LLM: turns on the llama.cpp Vulkan router defined in ./local-llm-module.nix.
# Per-host tweaks (e.g. contextSize) go in the host's own files.
# See ./README.md.
{ ... }:
{
  imports = [
    ./local-llm-module.nix
  ];

  # Everything else (port, context, models directory, GPU layers) has a default
  # in ./local-llm-module.nix.
  services.local-llm = {
    enable = true;
    user = "pj";
  };
}
