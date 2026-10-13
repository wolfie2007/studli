package dev.flutter.plugins.integration_test;

import androidx.annotation.NonNull;
import io.flutter.embedding.engine.plugins.FlutterPlugin;

/**
 * Release-only compatibility shim for Flutter's generated registrant.
 *
 * The Flutter tool currently writes dev-only plugins into
 * GeneratedPluginRegistrant.java while Gradle correctly omits their Android
 * implementations from release variants. Integration tests use the real
 * plugin from the debug source set; release builds register this inert shim.
 */
public final class IntegrationTestPlugin implements FlutterPlugin {
  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {}

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {}
}
