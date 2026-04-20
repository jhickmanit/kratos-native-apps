package com.ory.sample

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.ory.sample.session.SessionStore

sealed class Screen {
    object Login : Screen()
    object Register : Screen()
    object SignedIn : Screen()
}

class AppState(val sessionStore: SessionStore, resetOnInit: Boolean = false) {
    var screen by mutableStateOf<Screen>(Screen.Login)
    init {
        if (resetOnInit) sessionStore.clear()
        if (sessionStore.load() != null) screen = Screen.SignedIn
    }
    fun onSignedIn(token: String) { sessionStore.save(token); screen = Screen.SignedIn }
    fun signOut() { sessionStore.clear(); screen = Screen.Login }
}
