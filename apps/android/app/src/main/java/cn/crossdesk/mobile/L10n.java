package cn.crossdesk.mobile;

import android.content.Context;
import java.util.Locale;

/** Native resource lookup; never translates remote content, file names or protocol data. */
final class L10n {
    private static volatile Context application;
    static void initialize(Context context) { application = context.getApplicationContext(); }
    private static final java.util.Map<String, String> VI_EXTRA = new java.util.HashMap<>();
    static {
        VI_EXTRA.put("已保存密码管理", "Mật khẩu ID đã lưu");
        VI_EXTRA.put("还没有已保存的 ID 密码", "Chưa có mật khẩu ID nào được lưu");
        VI_EXTRA.put("编辑密码", "Chỉnh sửa mật khẩu");
        VI_EXTRA.put("远程关机", "Tắt nguồn");
        VI_EXTRA.put("远程重启", "Khởi động lại");
        VI_EXTRA.put("确认关闭远程电脑？", "Tắt nguồn máy tính từ xa?");
        VI_EXTRA.put("确认重启远程电脑？", "Khởi động lại máy tính từ xa?");
    }
    static String tr(String key) {
        Context context = application;
        Integer id = LocalizationKeys.IDS.get(key);
        if (context != null && id != null) return context.getString(id);
        Locale locale = context == null ? Locale.getDefault()
                : context.getResources().getConfiguration().getLocales().get(0);
        if ("vi".equals(locale.getLanguage()) && VI_EXTRA.containsKey(key)) {
            return VI_EXTRA.get(key);
        }
        return key;
    }
    static String format(String key, Object... args) {
        java.util.regex.Matcher matcher = java.util.regex.Pattern.compile("\\{(\\d+)\\}").matcher(tr(key));
        StringBuffer result = new StringBuffer();
        while (matcher.find()) {
            int index = Integer.parseInt(matcher.group(1));
            String value = index < args.length ? String.valueOf(args[index]) : matcher.group();
            matcher.appendReplacement(result, java.util.regex.Matcher.quoteReplacement(value));
        }
        matcher.appendTail(result);
        return result.toString();
    }
    static boolean isChinese() {
        Context context = application;
        Locale locale = context == null ? Locale.getDefault()
                : context.getResources().getConfiguration().getLocales().get(0);
        return locale.getLanguage().equals("zh");
    }
    private L10n() {}
}
