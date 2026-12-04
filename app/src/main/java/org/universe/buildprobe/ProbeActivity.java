package org.universe.buildprobe;

import android.app.Activity;
import android.os.Bundle;
import android.widget.TextView;

public class ProbeActivity extends Activity {
    static { System.loadLibrary("buildprobe"); }
    private native int probe();
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        TextView text = new TextView(this);
        text.setText("Synthetic ARM64 build probe: " + probe());
        setContentView(text);
    }
}
