package com.ory.sample

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.remember
import com.ory.sample.screens.LoginScreen
import com.ory.sample.screens.RegisterScreen
import com.ory.sample.screens.SignedInHomeScreen
import com.ory.sample.session.KeystoreSession

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val reset = intent?.getBooleanExtra("reset_session", false) == true

        setContent {
            MaterialTheme {
                Surface {
                    val state = remember {
                        AppState(KeystoreSession(applicationContext), resetOnInit = reset)
                    }
                    when (state.screen) {
                        Screen.Login    -> LoginScreen(state)
                        Screen.Register -> RegisterScreen(state)
                        Screen.SignedIn -> SignedInHomeScreen(state)
                    }
                }
            }
        }
    }
}
