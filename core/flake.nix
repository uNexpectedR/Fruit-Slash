{
  description = "fruit_slash_core: Basecamp core module for Fruit Slash (on gamekit)";

  inputs = {
    # Pin matches https://docs.logos.co/core/build-modules/build-and-run-a-logos-core-module.md
    # (Testnet v0.4.0). Do not follow `main` unless you are targeting a newer Basecamp.
    logos-module-builder.url = "github:logos-co/logos-module-builder/0.4.0";
    # Delivery 0.4 or newer is required: the leaderboard and the claim call it and rln_module by name.
    delivery_module.url = "github:logos-co/logos-delivery-module/v0.4.0";
    rln_module.follows = "delivery_module/rln_module";
  };

  outputs = inputs@{ logos-module-builder, ... }:
    logos-module-builder.lib.mkLogosModule {
      src = ./.;
      configFile = ./metadata.json;
      flakeInputs = inputs;
    };
}
