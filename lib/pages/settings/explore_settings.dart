part of pica_settings;

Widget buildExploreSettings(BuildContext context, bool popUp) {
  var searchSource = <String>[];
  for(var source in ComicSource.sources){
    searchSource.add(source.key);
  }

  return Column(
    children: [
      SettingsTitle("显示".tl),
      SelectSettingWithAppdata(
        icon: const Icon(Icons.home_outlined),
        title: "初始页面".tl,
        options: ["主页".tl, "收藏夹".tl, "发现".tl, "分类".tl],
        settingsIndex: 23,
      ),
      NewPageSetting(
        title: "网络收藏页面".tl,
        onTap: () => showPopUpWidget(App.globalContext!,
            MultiPagesFilter("网络收藏页面".tl, 68, networkFavorites())),
        icon: const Icon(Icons.local_activity_outlined),
      ),
      NewPageSetting(
          title: "探索页面".tl,
          onTap: () => setExplorePages(context),
          icon:  const Icon(Icons.explore_outlined)
      ),
      NewPageSetting(
          title: "分类页面".tl,
          onTap: () => showPopUpWidget(App.globalContext!,
              MultiPagesFilter("分类页面".tl, 67, categoryPages())),
          icon:  const Icon(Icons.account_tree_outlined)
      ),
      SelectSettingWithAppdata(
        icon: const Icon(Icons.list),
        title: "漫画列表显示方式".tl,
        options: ["连续模式".tl, "分页模式".tl],
        settingsIndex: 25,
      ),
      NewPageSetting(
          title: "关键词屏蔽".tl,
          onTap: () => App.to(context, () => const BlockingKeywordPage()),
          icon: const Icon(Icons.block)
      ),
      SwitchSetting(
        title: "完全隐藏屏蔽的作品".tl,
        settingsIndex: 83,
        icon: const Icon(Icons.visibility_off),
      ),
      SettingsTitle("工具".tl),
      SwitchSetting(
        title: "检查剪切板中的链接".tl,
        settingsIndex: 61,
        icon: const Icon(Icons.image),
      ),
      SelectSetting(
        leading: const Icon(Icons.search),
        title: "默认搜索源".tl,
        values: searchSource,
        initialValue: searchSource.indexOf(appdata.appSettings.initialSearchTarget),
        onChanged: (i) {
          appdata.appSettings.initialSearchTarget = searchSource[i];
          appdata.updateSettings();
        },
      ),
      StatefulBuilder(
        builder: (context, setState) {
          final idSources = <ComicSource>[];
          for (final source in ComicSource.sources) {
            if (source.idMatcher != null) {
              idSources.add(source);
            }
          }
          final preferredKey = appdata.settings.length > 116
              ? appdata.settings[116].trim()
              : '';
          final preferredIndex =
              idSources.indexWhere((s) => s.key == preferredKey) + 1;
          final preferredSource =
              preferredIndex > 0 ? idSources[preferredIndex - 1] : null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchSetting(
                title: "自动打开数字 ID",
                subTitle: "开启后，直接搜索命中的数字 ID 会直接打开对应漫画详情页，而不是进入搜索结果页",
                icon: const Icon(Icons.tag),
                settingsIndex: 115,
              ),
              SelectSetting(
                leading: const Icon(Icons.star_outline),
                title: "数字 ID 优先源",
                values: [
                  "不指定".tl,
                  for (final s in idSources) "${s.name.tl} (${s.key})",
                ],
                initialValue: preferredIndex,
                onChanged: (i) {
                  while (appdata.settings.length <= 116) {
                    appdata.settings.add("");
                  }
                  appdata.settings[116] = i == 0 ? "" : idSources[i - 1].key;
                  appdata.updateSettings();
                  setState(() {});
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  preferredSource == null
                      ? "当前优先源：不指定".tl
                      : "当前优先源：${preferredSource.name.tl}（${preferredSource.key}）",
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(
                  "数字 ID 搜索说明：\n"
                  "1. 仅当直接搜索（按回车、点搜索按钮或点搜索历史）的输入匹配某个漫画源声明的「数字 ID 规则」时生效；带空格的多词标签搜索、链接不受影响。\n"
                  "2. 数字 ID 规则由各漫画源自行声明，例如 JM：纯数字或 jm+数字；NHentai：纯数字、nh+数字或 nhentai+数字。「数字 ID 优先源」下拉列表只显示声明了 ID 规则的源。\n"
                  "3. 「自动打开数字 ID」开启：命中时不再进入搜索结果页，直接打开所选源的漫画详情页。关闭：仍进入搜索结果页，但使用选定的优先源去搜索。\n"
                  "4. 「数字 ID 优先源」只在本次命中的源中生效：优先源也命中时排在建议列表第一位并标注，同时作为直接搜索默认使用的源；选择「不指定」或优先源不匹配本次输入时，使用建议列表第一个（即源列表原始顺序的第一个匹配源）。\n"
                  "5. 建议列表始终保留：输入时仍会列出全部匹配的数字 ID 源，可随时手动点击其他源打开对应漫画。\n"
                  "6. 开启「聚合搜索」时，数字 ID 规则优先于聚合搜索；未命中数字 ID 规则时仍按聚合搜索处理。\n"
                  "7. 这两项设置随同步包同步（属于同步范围「浏览」分组）。",
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          );
        },
      ),
      SwitchSetting(
        title: "启用侧边翻页栏".tl,
        icon: const Icon(Icons.border_right),
        settingsIndex: 64,
      ),
      SelectSettingWithAppdata(
        title: "自动添加语言筛选".tl,
        settingsIndex: 69,
        options: ["无".tl, "chinese", "english", "japanese"],
        icon: const Icon(Icons.translate),
      ),
      SwitchSetting(
        title: "隐藏列表中的已读内容".tl,
        settingsIndex: 93,
        icon: const Icon(Icons.visibility_off),
      ),
      StatefulBuilder(
        builder: (context, setState) {
          final threshold = appdata.appSettings.hideReadThresholdInList;
          if (App.isFluent) {
            return fluent.ListTile(
              leading: const Icon(Icons.tune),
              title: Text("隐藏的阅读进度阈值".tl),
              subtitle: fluent.Slider(
                value: threshold.toDouble(),
                min: 0,
                max: 100,
                divisions: 20,
                onChanged: (v) {
                  setState(() {
                    appdata.appSettings.hideReadThresholdInList =
                        v.round();
                  });
                  appdata.updateSettings();
                },
              ),
              trailing: Text("$threshold%"),
            );
          }
          return ListTile(
            leading: const Icon(Icons.tune),
            title: Text("隐藏的阅读进度阈值".tl),
            subtitle: Slider(
              value: threshold.toDouble(),
              min: 0,
              max: 100,
              divisions: 20,
              label: "$threshold%",
              onChanged: (v) {
                setState(() {
                  appdata.appSettings.hideReadThresholdInList = v.round();
                });
                appdata.updateSettings();
              },
            ),
            trailing: Text("$threshold%"),
          );
        },
      ),
      SelectSetting(
        leading: const Icon(Icons.history),
        title: "主页历史记录样式".tl,
        values: ["显示封面".tl, "不显示封面".tl],
        initialValue: appdata.appSettings.homePageHistoryDisplayType,
        onChanged: (i) {
          appdata.appSettings.homePageHistoryDisplayType = i;
          appdata.updateSettings();
          StateController.findOrNull(tag: "me_page_history")?.update();
        },
      ),
      SettingsTitle("漫画块".tl),
      SelectSetting(
        leading: const Icon(Icons.web),
        title: "漫画块显示模式".tl,
        initialValue: int.parse(appdata.settings[44].split(',').first),
        onChanged: (i) {
          var settings = appdata.settings[44].split(',');
          settings[0] = i.toString();
          if(settings.length == 1){
            settings.add("1.0");
          }
          appdata.settings[44] = settings.join(',');
          appdata.updateSettings();
          MyApp.updater?.call();
        },
        values: ["详细".tl, "简略".tl],
      ),
      StatefulBuilder(builder: (context, setState){
        if (App.isFluent) {
          return fluent.ListTile(
            leading: const Icon(Icons.crop_free),
            title: Text("漫画块大小".tl),
            subtitle: fluent.Slider(
              max: 1.25,
              min: 0.75,
              divisions: 10,
              value: double.parse(appdata.settings[44].split(',').elementAtOrNull(1) ?? "1.00"),
              onChangeEnd: (v){
                appdata.updateSettings();
              },
              onChanged: (v) {
                var settings = appdata.settings[44].split(',');
                if(settings.length == 1){
                  settings.add(v.toStringAsFixed(2));
                } else {
                  settings[1] = v.toStringAsFixed(2);
                }
                setState((){
                  appdata.settings[44] = settings.join(',');
                });
              },
            ),
            trailing: Text(appdata.settings[44].split(',').elementAtOrNull(1) ?? "1.00"),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SizedBox(
            width: double.infinity,
            height: 64,
            child: Row(
              children: [
                const SizedBox(width: 16,),
                const Icon(Icons.crop_free),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 12,
                        right: 0,
                        child: Text("漫画块大小".tl, style: const TextStyle(
                            fontSize: 16
                        ),),
                      ),
                      Positioned(
                        left: -8,
                        right: 0,
                        bottom: 0,
                        child: Slider(
                          max: 1.25,
                          min: 0.75,
                          divisions: 10,
                          value: double.parse(appdata.settings[44].split(',').elementAtOrNull(1) ?? "1.00"),
                          overlayColor: WidgetStateColor.resolveWith(
                                  (states) => Colors.transparent),
                          onChangeEnd: (v){
                            appdata.updateSettings();
                          },
                          onChanged: (v) {
                            var settings = appdata.settings[44].split(',');
                            if(settings.length == 1){
                              settings.add(v.toStringAsFixed(2));
                            } else {
                              settings[1] = v.toStringAsFixed(2);
                            }
                            setState((){
                              appdata.settings[44] = settings.join(',');
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                Text(appdata.settings[44].split(',').elementAtOrNull(1) ?? "1.00"),
                const SizedBox(width: 32,),
              ],
            ),
          ),
        );
      }),
      SelectSettingWithAppdata(
        title: "漫画块缩略图布局".tl,
        settingsIndex: 66,
        options: ["覆盖".tl, "容纳".tl],
        icon: const Icon(Icons.image),
      ),
      SwitchSetting(
        title: "显示收藏状态".tl,
        settingsIndex: 72,
        icon: const Icon(Icons.bookmark),
      ),
      SwitchSetting(
        title: "显示阅读位置".tl,
        settingsIndex: 73,
        icon: const Icon(Icons.history_toggle_off),
      ),
      StatefulBuilder(builder: (context, setState){
        if (App.isFluent) {
          return fluent.ListTile(
            leading: const Icon(Icons.crop_free),
            title: Text("图片收藏大小".tl),
            subtitle: fluent.Slider(
              max: 1.25,
              min: 0.75,
              divisions: 10,
              value: double.parse(appdata.settings[74]),
              onChangeEnd: (v){
                appdata.updateSettings();
              },
              onChanged: (v) {
                setState((){
                  appdata.settings[74] = v.toStringAsFixed(2);
                });
              },
            ),
            trailing: Text(appdata.settings[74]),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SizedBox(
            width: double.infinity,
            height: 64,
            child: Row(
              children: [
                const SizedBox(width: 16,),
                const Icon(Icons.crop_free),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 12,
                        right: 0,
                        child: Text("图片收藏大小".tl, style: const TextStyle(
                            fontSize: 16
                        ),),
                      ),
                      Positioned(
                        left: -8,
                        right: 0,
                        bottom: 0,
                        child: Slider(
                          max: 1.25,
                          min: 0.75,
                          divisions: 10,
                          value: double.parse(appdata.settings[74]),
                          overlayColor: WidgetStateColor.resolveWith(
                                  (states) => Colors.transparent),
                          onChangeEnd: (v){
                            appdata.updateSettings();
                          },
                          onChanged: (v) {
                            setState((){
                              appdata.settings[74] = v.toStringAsFixed(2);
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                Text(appdata.settings[74]),
                const SizedBox(width: 32,),
              ],
            ),
          ),
        );
      }),
      Padding(padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom))
    ],
  );
}

Map<String, String> categoryPages(){
  return {
    for(var source in ComicSource.sources)
      if(source.categoryData != null)
        source.categoryData!.key: source.categoryData!.title.tl
  };
}

Map<String, String> networkFavorites(){
  return {
    for(var source in ComicSource.sources)
      if(source.favoriteData != null)
        source.key: source.favoriteData!.title.tl
  };
}
