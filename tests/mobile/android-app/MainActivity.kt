package dev.goforge.score

import android.app.Activity
import android.os.Bundle
import android.view.Gravity
import android.widget.TextView

class MainActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val output = TextView(this)
        output.gravity = Gravity.CENTER
        output.textSize = 24f
        output.text = scoreReport()
        setContentView(output)
    }
}
