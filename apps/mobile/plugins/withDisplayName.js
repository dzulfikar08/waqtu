// The name people see under the icon. expo.name stays "Waqtu" because prebuild names the iOS project,
// scheme and .app after it, and the release workflows build Waqtu.xcworkspace / -scheme Waqtu.
const {
  withInfoPlist,
  withStringsXml,
  AndroidConfig,
} = require("expo/config-plugins");

module.exports = function withDisplayName(config, { name }) {
  config = withInfoPlist(config, (c) => {
    c.modResults.CFBundleDisplayName = name;
    return c;
  });
  return withStringsXml(config, (c) => {
    c.modResults = AndroidConfig.Strings.setStringItem(
      [
        AndroidConfig.Resources.buildResourceItem({
          name: "app_name",
          value: name,
        }),
      ],
      c.modResults,
    );
    return c;
  });
};
