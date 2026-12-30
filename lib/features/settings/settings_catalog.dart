class SettingOption {
  const SettingOption(this.value, this.label);
  final String value;
  final String label;
}

class SettingDefinition {
  const SettingDefinition({
    required this.key,
    required this.title,
    this.description,
    this.type = SettingType.toggle,
    this.defaultValue,
    this.options = const [],
    this.min = 0,
    this.max = 100,
    this.step = 1,
  });

  final String key;
  final String title;
  final String? description;
  final SettingType type;
  final Object? defaultValue;
  final List<SettingOption> options;
  final double min;
  final double max;
  final double step;
}

enum SettingType { toggle, choice, slider, text, multiChoice }


const appearanceGroups = <String, List<SettingDefinition>>{
  'Theme': [
    SettingDefinition(key: 'appearance.theme_mode', title: 'App theme mode', type: SettingType.choice, defaultValue: 'system', options: [SettingOption('system', 'Follow system'), SettingOption('light', 'Light'), SettingOption('dark', 'Dark')]),
    SettingDefinition(key: 'appearance.app_theme', title: 'App theme', type: SettingType.choice, defaultValue: 'default', options: [
      SettingOption('default', 'Default'), SettingOption('monet', 'Monet'), SettingOption('cloudflare', 'Cloudflare'), SettingOption('cottoncandy', 'Cotton Candy'), SettingOption('doom', 'Doom'), SettingOption('green_apple', 'Green Apple'), SettingOption('lavender', 'Lavender'), SettingOption('matrix', 'Matrix'), SettingOption('midnight_dusk', 'Midnight Dusk'), SettingOption('mocha', 'Mocha'), SettingOption('sapphire', 'Sapphire'), SettingOption('nord', 'Nord'), SettingOption('strawberry_daiquiri', 'Strawberry Daiquiri'), SettingOption('tako', 'Tako'), SettingOption('teal_turquoise', 'Teal Turquoise'), SettingOption('tidal_wave', 'Tidal Wave'), SettingOption('yinyang', 'Yin Yang'), SettingOption('yotsuba', 'Yotsuba'), SettingOption('monochrome', 'Monochrome'),
    ]),
    SettingDefinition(key: 'appearance.pure_black', title: 'Pure black dark theme', description: 'Use a true black background in dark mode.', defaultValue: false),
  ],
  'Display': [
    SettingDefinition(key: 'appearance.language', title: 'App language', type: SettingType.choice, defaultValue: 'system', options: [SettingOption('system', 'System default'), SettingOption('en', 'English'), SettingOption('hi', 'Hindi'), SettingOption('te', 'Telugu')]),
    SettingDefinition(key: 'appearance.tablet_ui', title: 'Tablet UI mode', type: SettingType.choice, defaultValue: 'automatic', options: [SettingOption('automatic', 'Automatic'), SettingOption('always', 'Always'), SettingOption('landscape', 'Landscape'), SettingOption('never', 'Never')]),
    SettingDefinition(key: 'appearance.start_screen', title: 'Start screen', type: SettingType.choice, defaultValue: 'ANIME', options: [SettingOption('ANIME', 'Anime'), SettingOption('MANGA', 'Manga'), SettingOption('UPDATES', 'Updates'), SettingOption('HISTORY', 'History'), SettingOption('BROWSE', 'Browse')]),
    SettingDefinition(key: 'appearance.navigation_style', title: 'Navigation style', type: SettingType.choice, defaultValue: 'MOVE_MANGA_TO_MORE', options: [SettingOption('MOVE_MANGA_TO_MORE', 'Move Manga to More'), SettingOption('MOVE_UPDATES_TO_MORE', 'Move Updates to More'), SettingOption('MOVE_HISTORY_TO_MORE', 'Move History to More'), SettingOption('MOVE_BROWSE_TO_MORE', 'Move Browse to More')]),
    SettingDefinition(key: 'appearance.date_format', title: 'Date format', type: SettingType.choice, defaultValue: '', options: [SettingOption('', 'Default'), SettingOption('MM/dd/yy', 'MM/dd/yy'), SettingOption('dd/MM/yy', 'dd/MM/yy'), SettingOption('yyyy-MM-dd', 'yyyy-MM-dd'), SettingOption('dd MMM yyyy', 'dd MMM yyyy'), SettingOption('MMM dd, yyyy', 'MMM dd, yyyy')]),
    SettingDefinition(key: 'appearance.relative_time', title: 'Relative time format', description: 'Show relative dates such as Today and Yesterday where dates are displayed.', defaultValue: true),
  ],
};

const libraryGroups = <String, List<SettingDefinition>>{
  'General categories': [
    SettingDefinition(key: 'library.categorized_display', title: 'Categorized display settings', description: 'Keep display preferences independently for each category.', defaultValue: true),
    SettingDefinition(key: 'library.hide_hidden_categories', title: 'Hide hidden categories', defaultValue: true),
    SettingDefinition(key: 'library.default_anime_category', title: 'Default anime category', type: SettingType.choice, defaultValue: 'default', options: [SettingOption('default', 'Default'), SettingOption('watching', 'Watching'), SettingOption('planned', 'Plan to watch'), SettingOption('completed', 'Completed')]),
    SettingDefinition(key: 'library.default_manga_category', title: 'Default manga category', type: SettingType.choice, defaultValue: 'default', options: [SettingOption('default', 'Default'), SettingOption('reading', 'Reading'), SettingOption('planned', 'Plan to read'), SettingOption('completed', 'Completed')]),
  ],
  'Library updates': [
    SettingDefinition(key: 'library.update_interval', title: 'Automatic update interval', type: SettingType.choice, defaultValue: '24', options: [SettingOption('0', 'Never'), SettingOption('12', 'Every 12 hours'), SettingOption('24', 'Every 24 hours'), SettingOption('48', 'Every 48 hours'), SettingOption('72', 'Every 72 hours')]),
    SettingDefinition(key: 'library.update_restriction', title: 'Update restrictions', type: SettingType.multiChoice, defaultValue: ['wifi'], options: [SettingOption('wifi', 'Wi-Fi only'), SettingOption('charging', 'While charging'), SettingOption('idle', 'When device is idle')]),
    SettingDefinition(key: 'library.refresh_metadata', title: 'Refresh metadata', description: 'Refresh titles and details during library updates.', defaultValue: false),
    SettingDefinition(key: 'library.smart_update', title: 'Smart update', description: 'Avoid unnecessary updates when possible.', defaultValue: true),
    SettingDefinition(key: 'library.show_update_badge', title: 'Show update tab badge', defaultValue: true),
    SettingDefinition(key: 'library.update_anime_categories', title: 'Anime categories to update', type: SettingType.multiChoice, defaultValue: ['all'], options: [SettingOption('all', 'All categories'), SettingOption('watching', 'Watching'), SettingOption('planned', 'Plan to watch'), SettingOption('completed', 'Completed'), SettingOption('on_hold', 'On hold')]),
    SettingDefinition(key: 'library.update_manga_categories', title: 'Manga categories to update', type: SettingType.multiChoice, defaultValue: ['all'], options: [SettingOption('all', 'All categories'), SettingOption('reading', 'Reading'), SettingOption('planned', 'Plan to read'), SettingOption('completed', 'Completed'), SettingOption('on_hold', 'On hold')]),
  ],
  'Season updates': [
    SettingDefinition(key: 'library.season_refresh', title: 'Refresh season metadata', defaultValue: true),
    SettingDefinition(key: 'library.season_update', title: 'Update seasonal anime', defaultValue: true),
  ],
  'Manga behaviour': [
    SettingDefinition(key: 'library.chapter_swipe_start', title: 'Swipe start action', type: SettingType.choice, defaultValue: 'unread', options: [SettingOption('none', 'None'), SettingOption('read', 'Mark as read'), SettingOption('unread', 'Mark as unread'), SettingOption('download', 'Download')]),
    SettingDefinition(key: 'library.chapter_swipe_end', title: 'Swipe end action', type: SettingType.choice, defaultValue: 'download', options: [SettingOption('none', 'None'), SettingOption('read', 'Mark as read'), SettingOption('unread', 'Mark as unread'), SettingOption('download', 'Download')]),
    SettingDefinition(key: 'library.duplicate_chapter_read', title: 'Mark duplicate chapters as read', type: SettingType.multiChoice, defaultValue: [], options: [SettingOption('same_title', 'Same title'), SettingOption('same_number', 'Same chapter number'), SettingOption('same_scanlator', 'Same scanlator')]),
  ],
  'Anime behaviour': [
    SettingDefinition(key: 'library.episode_swipe_start', title: 'Swipe start action', type: SettingType.choice, defaultValue: 'seen', options: [SettingOption('none', 'None'), SettingOption('seen', 'Mark as seen'), SettingOption('unseen', 'Mark as unseen'), SettingOption('download', 'Download')]),
    SettingDefinition(key: 'library.episode_swipe_end', title: 'Swipe end action', type: SettingType.choice, defaultValue: 'download', options: [SettingOption('none', 'None'), SettingOption('seen', 'Mark as seen'), SettingOption('unseen', 'Mark as unseen'), SettingOption('download', 'Download')]),
    SettingDefinition(key: 'library.duplicate_episode_seen', title: 'Mark duplicate episodes as seen', type: SettingType.multiChoice, defaultValue: [], options: [SettingOption('same_title', 'Same title'), SettingOption('same_number', 'Same episode number'), SettingOption('same_season', 'Same season')]),
  ],
};

const readerGroups = <String, List<SettingDefinition>>{
  'General': [
    SettingDefinition(key: 'reader.default_mode', title: 'Default viewer', type: SettingType.choice, defaultValue: 'left_to_right', options: [SettingOption('left_to_right', 'Left to right'), SettingOption('right_to_left', 'Right to left'), SettingOption('vertical', 'Vertical'), SettingOption('webtoon', 'Webtoon'), SettingOption('continuous_vertical', 'Continuous vertical')]),
    SettingDefinition(key: 'reader.double_tap_speed', title: 'Double-tap animation speed', type: SettingType.choice, defaultValue: 'normal', options: [SettingOption('off', 'Off'), SettingOption('fast', 'Fast'), SettingOption('normal', 'Normal')]),
    SettingDefinition(key: 'reader.show_reading_mode', title: 'Show reading mode', defaultValue: true),
    SettingDefinition(key: 'reader.show_navigation_mode', title: 'Show navigation mode', defaultValue: true),
    SettingDefinition(key: 'reader.page_transitions', title: 'Page transitions', defaultValue: true),
  ],
  'Display': [
    SettingDefinition(key: 'reader.orientation', title: 'Screen orientation', type: SettingType.choice, defaultValue: 'automatic', options: [SettingOption('automatic', 'Automatic'), SettingOption('portrait', 'Portrait'), SettingOption('landscape', 'Landscape'), SettingOption('locked', 'Lock current')]),
    SettingDefinition(key: 'reader.theme', title: 'Reader theme', type: SettingType.choice, defaultValue: 'automatic', options: [SettingOption('white', 'White'), SettingOption('black', 'Black'), SettingOption('gray', 'Gray'), SettingOption('automatic', 'Automatic')]),
    SettingDefinition(key: 'reader.fullscreen', title: 'Fullscreen', defaultValue: true),
    SettingDefinition(key: 'reader.cutout_short', title: 'Use short display cutout area', defaultValue: false),
    SettingDefinition(key: 'reader.keep_screen_on', title: 'Keep screen on', defaultValue: true),
    SettingDefinition(key: 'reader.show_page_number', title: 'Show page number', defaultValue: true),
  ],
  'E-Ink': [
    SettingDefinition(key: 'reader.flash_on_page_change', title: 'Flash on page change', description: 'Reduce ghosting on supported E-Ink displays.', defaultValue: false),
    SettingDefinition(key: 'reader.flash_duration', title: 'Flash duration', type: SettingType.slider, defaultValue: 5, min: 1, max: 15),
    SettingDefinition(key: 'reader.flash_interval', title: 'Flash every N pages', type: SettingType.slider, defaultValue: 1, min: 1, max: 10),
    SettingDefinition(key: 'reader.flash_color', title: 'Flash colour', type: SettingType.choice, defaultValue: 'black', options: [SettingOption('black', 'Black'), SettingOption('white', 'White'), SettingOption('white_black', 'White then black')]),
  ],
  'Reading': [
    SettingDefinition(key: 'reader.skip_read', title: 'Skip read chapters', defaultValue: false),
    SettingDefinition(key: 'reader.skip_filtered', title: 'Skip filtered chapters', defaultValue: false),
    SettingDefinition(key: 'reader.skip_duplicate', title: 'Skip duplicate chapters', defaultValue: false),
    SettingDefinition(key: 'reader.always_show_transition', title: 'Always show chapter transition', defaultValue: false),
    SettingDefinition(key: 'reader.preserve_position', title: 'Preserve reading position', defaultValue: true),
  ],
  'Pager viewer': [
    SettingDefinition(key: 'reader.pager_navigation', title: 'Navigation mode', type: SettingType.choice, defaultValue: 'tap', options: [SettingOption('tap', 'Tap zones'), SettingOption('kindle', 'Kindle'), SettingOption('l_shaped', 'L-shaped'), SettingOption('edge', 'Edge'), SettingOption(' none', 'Disabled')]),
    SettingDefinition(key: 'reader.tap_invert', title: 'Invert tap zones', type: SettingType.choice, defaultValue: 'none', options: [SettingOption('none', 'None'), SettingOption('horizontal', 'Horizontal'), SettingOption('vertical', 'Vertical'), SettingOption('both', 'Both')]),
    SettingDefinition(key: 'reader.image_scale', title: 'Image scale type', type: SettingType.choice, defaultValue: 'fit_screen', options: [SettingOption('fit_screen', 'Fit screen'), SettingOption('fit_width', 'Fit width'), SettingOption('fit_height', 'Fit height'), SettingOption('original', 'Original size'), SettingOption('stretch', 'Stretch')]),
    SettingDefinition(key: 'reader.zoom_start', title: 'Zoom start position', type: SettingType.choice, defaultValue: 'center', options: [SettingOption('center', 'Center'), SettingOption('left', 'Left'), SettingOption('right', 'Right')]),
    SettingDefinition(key: 'reader.crop_borders', title: 'Crop borders', defaultValue: false),
    SettingDefinition(key: 'reader.landscape_zoom', title: 'Zoom in landscape', defaultValue: true),
    SettingDefinition(key: 'reader.navigate_pan', title: 'Navigate with pan', defaultValue: true),
    SettingDefinition(key: 'reader.dual_page_split', title: 'Split double pages', defaultValue: false),
    SettingDefinition(key: 'reader.dual_page_invert', title: 'Invert double-page order', defaultValue: false),
    SettingDefinition(key: 'reader.page_rotate', title: 'Rotate pages', defaultValue: false),
    SettingDefinition(key: 'reader.page_rotate_invert', title: 'Invert page rotation', defaultValue: false),
  ],
  'Webtoon viewer': [
    SettingDefinition(key: 'reader.webtoon_navigation', title: 'Navigation mode', type: SettingType.choice, defaultValue: 'tap', options: [SettingOption('tap', 'Tap zones'), SettingOption('continuous', 'Continuous'), SettingOption('edge', 'Edge')]),
    SettingDefinition(key: 'reader.webtoon_invert', title: 'Invert tap zones', type: SettingType.choice, defaultValue: 'none', options: [SettingOption('none', 'None'), SettingOption('horizontal', 'Horizontal'), SettingOption('vertical', 'Vertical'), SettingOption('both', 'Both')]),
    SettingDefinition(key: 'reader.webtoon_padding', title: 'Side padding', type: SettingType.slider, defaultValue: 0, min: 0, max: 30),
    SettingDefinition(key: 'reader.webtoon_hide_threshold', title: 'Hide threshold', type: SettingType.choice, defaultValue: 'medium', options: [SettingOption('low', 'Low'), SettingOption('medium', 'Medium'), SettingOption('high', 'High')]),
    SettingDefinition(key: 'reader.webtoon_crop_borders', title: 'Crop borders', defaultValue: false),
    SettingDefinition(key: 'reader.webtoon_dual_split', title: 'Split double pages', defaultValue: false),
    SettingDefinition(key: 'reader.webtoon_dual_invert', title: 'Invert double-page order', defaultValue: false),
    SettingDefinition(key: 'reader.webtoon_rotate', title: 'Rotate pages', defaultValue: false),
    SettingDefinition(key: 'reader.webtoon_rotate_invert', title: 'Invert page rotation', defaultValue: false),
    SettingDefinition(key: 'reader.double_tap_zoom', title: 'Double-tap to zoom', defaultValue: true),
    SettingDefinition(key: 'reader.disable_zoom_out', title: 'Disable zooming out', defaultValue: false),
  ],
  'Reader navigation': [
    SettingDefinition(key: 'reader.volume_keys', title: 'Use volume keys to navigate', defaultValue: false),
    SettingDefinition(key: 'reader.volume_keys_inverted', title: 'Invert volume-key navigation', defaultValue: false),
  ],
  'Reader actions': [
    SettingDefinition(key: 'reader.long_tap', title: 'Enable long-tap actions', defaultValue: true),
    SettingDefinition(key: 'reader.folder_per_manga', title: 'Create folder per manga', description: 'Organize downloaded chapters into separate manga folders.', defaultValue: false),
  ],
};
