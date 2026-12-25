import { BaseConfig } from "jsr:@shougo/dpp-vim/config";
import type { ConfigArguments, ConfigReturn } from "jsr:@shougo/dpp-vim/config";
import type { Plugin } from "jsr:@shougo/dpp-vim/types";

export class Config extends BaseConfig {
  override async config(args: ConfigArguments): Promise<ConfigReturn> {
    args.contextBuilder.setGlobal({ protocols: ["git"] });

    const [context, options] = await args.contextBuilder.get(args.denops);
    const protocols = await args.dpp.getProtocols(args.denops, options);
    const tomlPath = "~/.config/nvim/plugins.toml";

    let plugins: Plugin[] = [];
    let stateLines: string[] = [];

    const [tomlExt, tomlOptions, tomlParams] = await args.dpp.getExt(
      args.denops,
      options,
      "toml",
    );
    if (tomlExt) {
      const toml = await tomlExt.actions.load.callback({
        denops: args.denops,
        context,
        options,
        protocols,
        extOptions: tomlOptions,
        extParams: tomlParams,
        actionParams: { path: tomlPath },
      }) as { plugins?: Plugin[] };
      plugins = toml.plugins ?? [];
    }

    // on_ft や on_cmd などを指定したプラグインを遅延読み込みにする
    const [lazyExt, lazyOptions, lazyParams] = await args.dpp.getExt(
      args.denops,
      options,
      "lazy",
    );
    if (lazyExt) {
      const lazy = await lazyExt.actions.makeState.callback({
        denops: args.denops,
        context,
        options,
        protocols,
        extOptions: lazyOptions,
        extParams: lazyParams,
        actionParams: { plugins },
      }) as { plugins: Plugin[]; stateLines: string[] };
      plugins = lazy.plugins;
      stateLines = lazy.stateLines;
    }

    return { plugins, stateLines };
  }
}
