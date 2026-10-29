package app.studli.runtime;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/** Registered by Flutter on foreground and WorkManager engines alike. */
public final class StudliRuntimePlugin implements FlutterPlugin {
    public interface Host {
        void onRuntimeCall(MethodCall call, MethodChannel.Result result);
    }

    private MethodChannel channel;

    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        channel = new MethodChannel(binding.getBinaryMessenger(), "studli/runtime");
        Object application = binding.getApplicationContext();
        channel.setMethodCallHandler((call, result) -> {
            if (application instanceof Host) {
                ((Host) application).onRuntimeCall(call, result);
            } else {
                result.error("runtime_host", "Android runtime host is unavailable.", null);
            }
        });
    }

    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        channel = null;
    }
}
