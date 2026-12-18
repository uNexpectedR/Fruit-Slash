{
  description = "Fruit Slash — HTML canvas fruit-slicing game packaged as a Logos Basecamp ui_qml module";

  inputs = {
    # Pin matches https://docs.logos.co/core/build-modules/build-and-run-a-logos-core-module.md
    # (Testnet v0.4.0). Do not follow `main` unless you are targeting a newer Basecamp.
    logos-module-builder.url = "github:logos-co/logos-module-builder/0.4.0";
  };

  outputs = inputs@{ logos-module-builder, ... }:
    logos-module-builder.lib.mkLogosQmlModule {
      src = ./.;
      configFile = ./metadata.json;
      flakeInputs = inputs;
    };
}
