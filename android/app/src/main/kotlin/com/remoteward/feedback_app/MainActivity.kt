package com.remoteward.feedback_app

import io.flutter.embedding.android.FlutterFragmentActivity

/**
 * Extends FlutterFragmentActivity rather than FlutterActivity.
 *
 * local_auth shows the system BiometricPrompt, which is a fragment and
 * therefore needs a FragmentActivity host. With a plain FlutterActivity the
 * export prompt fails at runtime with "no FragmentActivity".
 */
class MainActivity : FlutterFragmentActivity()
