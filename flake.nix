{
  description = "Fruit Slash — Basecamp gamekit module (fruit_slash_core + QML view)";

  inputs = {
    # Pin matches https://docs.logos.co/core/build-modules/build-and-run-a-logos-core-module.md
    # (Testnet v0.4.0). Do not follow `main` unless you are targeting a newer Basecamp.
    logos-module-builder.url = "github:logos-co/logos-module-builder/0.4.0";
    fruit_slash_core.url = "path:./core";
    fruit_slash_core.inputs.logos-module-builder.follows = "logos-module-builder";
  };

  outputs = inputs@{ logos-module-builder, ... }:
    logos-module-builder.lib.mkLogosQmlModule {
      src = ./ui;
      configFile = ./ui/metadata.json;
      flakeInputs = inputs;
    };
}
