package tf.trom.mindstorm

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Repo.init(this)
        VaultRepo.init(this)
        Demo.init(this, intent)
        I18n.load(this, Repo.prefs.uiLang)
        setContent { MindApp() }
    }
}
