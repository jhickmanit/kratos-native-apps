package com.ory.sample.flows.models

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerialName
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonPrimitive

@Serializable
enum class UiNodeGroup {
    @SerialName("default")          DEFAULT,
    @SerialName("password")         PASSWORD,
    @SerialName("profile")          PROFILE,
    @SerialName("oidc")             OIDC,
    @SerialName("code")             CODE,
    @SerialName("webauthn")         WEBAUTHN,
    @SerialName("passkey")          PASSKEY,
    @SerialName("totp")             TOTP,
    @SerialName("lookup_secret")    LOOKUP_SECRET,
    @SerialName("link")             LINK,
    /** Default login mode on Ory Network — two-step identifier-first. */
    @SerialName("identifier_first") IDENTIFIER_FIRST,
    UNKNOWN;
}

@Serializable
data class UiNode(
    val type: String,
    val group: UiNodeGroup,
    val attributes: UiNodeAttributes,
    val messages: List<UiText> = emptyList(),
    val meta: UiMeta? = null
)

@Serializable(with = UiNodeAttributesSerializer::class)
sealed class UiNodeAttributes {
    data class Input(val attrs: UiInputAttributes) : UiNodeAttributes()
    data class Anchor(val attrs: UiAnchorAttributes) : UiNodeAttributes()
    data class Text(val attrs: UiTextAttributes) : UiNodeAttributes()
    object Unknown : UiNodeAttributes()
}

object UiNodeAttributesSerializer : KSerializer<UiNodeAttributes> {
    override val descriptor: SerialDescriptor =
        buildClassSerialDescriptor("UiNodeAttributes")

    override fun deserialize(decoder: Decoder): UiNodeAttributes {
        val jsonDecoder = decoder as? JsonDecoder
            ?: return UiNodeAttributes.Unknown
        val obj = jsonDecoder.decodeJsonElement() as? JsonObject ?: return UiNodeAttributes.Unknown
        val nodeType = obj["node_type"]?.jsonPrimitive?.contentOrNull
        val json = jsonDecoder.json
        return when (nodeType) {
            "input"  -> UiNodeAttributes.Input(json.decodeFromJsonElement(UiInputAttributes.serializer(), obj))
            "a"      -> UiNodeAttributes.Anchor(json.decodeFromJsonElement(UiAnchorAttributes.serializer(), obj))
            "text"   -> UiNodeAttributes.Text(json.decodeFromJsonElement(UiTextAttributes.serializer(), obj))
            else     -> UiNodeAttributes.Unknown
        }
    }

    override fun serialize(encoder: Encoder, value: UiNodeAttributes) {
        error("decode-only")
    }
}

@Serializable
data class UiInputAttributes(
    val name: String,
    val type: String,
    val value: AnyPrimitive? = null,
    val required: Boolean? = null,
    val disabled: Boolean? = null,
    val label: UiText? = null
)

@Serializable
data class UiAnchorAttributes(val href: String, val title: UiText, val id: String)

@Serializable
data class UiTextAttributes(val text: UiText, val id: String)

@Serializable
data class UiText(val id: Int, val text: String, val type: String? = null)

@Serializable
data class UiMeta(val label: UiText? = null)

@Serializable(with = AnyPrimitiveSerializer::class)
sealed class AnyPrimitive {
    data class Str(val value: String) : AnyPrimitive()
    data class Bool(val value: Boolean) : AnyPrimitive()
    data class Num(val value: Double) : AnyPrimitive()
    object Null : AnyPrimitive()

    fun stringValue(): String = when (this) {
        is Str  -> value
        is Bool -> value.toString()
        is Num  -> if (value.rem(1.0) == 0.0) value.toLong().toString() else value.toString()
        Null    -> ""
    }
}

object AnyPrimitiveSerializer : KSerializer<AnyPrimitive> {
    override val descriptor: SerialDescriptor = String.serializer().descriptor

    override fun deserialize(decoder: Decoder): AnyPrimitive {
        val jd = decoder as? JsonDecoder ?: return AnyPrimitive.Null
        val el = jd.decodeJsonElement()
        val prim = el as? JsonPrimitive ?: return AnyPrimitive.Null
        prim.booleanOrNull?.let { return AnyPrimitive.Bool(it) }
        prim.doubleOrNull?.let { return AnyPrimitive.Num(it) }
        return AnyPrimitive.Str(prim.content)
    }

    override fun serialize(encoder: Encoder, value: AnyPrimitive) {
        error("decode-only")
    }
}
