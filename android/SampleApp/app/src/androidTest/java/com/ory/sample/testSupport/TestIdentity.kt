package com.ory.sample.testSupport

import java.util.UUID

data class TestIdentity(val id: String, val email: String, val password: String) {
    suspend fun cleanup() { runCatching { AdminApi.deleteIdentity(id) } }

    companion object {
        suspend fun make(): TestIdentity {
            val email = "itest-${UUID.randomUUID().toString().lowercase()}@kratos-native-samples.example"
            val password = "Correct-Horse-Battery-Staple-42!"
            val id = AdminApi.createIdentity(email, password)
            return TestIdentity(id, email, password)
        }
    }
}
