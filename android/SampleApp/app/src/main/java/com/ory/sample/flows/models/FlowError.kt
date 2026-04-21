package com.ory.sample.flows.models

sealed class FlowError : Exception() {
    data class Validation(val flow: Flow) : FlowError()
    data class RequiresAal(val body: String) : FlowError()
    data class Network(val throwable: Throwable) : FlowError()
    data class Decoding(val throwable: Throwable) : FlowError()
    data class Server(val statusCode: Int, val body: String) : FlowError()
}
