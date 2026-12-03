namespace Carol.Utils.Debug {
    #if ANDROID
    [CCode (cname = "__android_log_write", cheader_filename = "android/log.h")]
    private extern int android_log(int priority, string tag, string text);

    private void write(int priority, string prefix, string message) {
        android_log(priority, "carol", message);
    }
    #else
    private void write(int priority, string prefix, string message) {
        stdout.printf("%s %s\n", prefix, message);
    }
    #endif

    public void trace(string message) {
        #if DEBUG
        write(3, "\x1b[34m[DEBUG]\x1b[0m", message);
        #endif
    }

    public void info(string message) {
        write(4, "\x1b[32m[INFO]\x1b[0m", message);
    }

    public void warn(string message) {
        write(5, "\x1b[33m[WARN]\x1b[0m", message);
    }

    public void error(string message) {
        write(6, "\x1b[31m[ERROR]\x1b[0m", message);
    }
}
