package io.github.ccch1mneyyy.dsh_app.phone.skills

import io.github.ccch1mneyyy.dsh_app.phone.Json
import io.github.ccch1mneyyy.dsh_app.phone.PhoneScreen
import io.github.ccch1mneyyy.dsh_app.phone.runtime.OpenTarget
import io.github.ccch1mneyyy.dsh_app.phone.runtime.PhonePlanParser
import io.github.ccch1mneyyy.dsh_app.phone.runtime.PlanAction
import io.github.ccch1mneyyy.dsh_app.phone.runtime.PlanCondition
import io.github.ccch1mneyyy.dsh_app.phone.runtime.PlanParseException
import org.junit.Assert.*
import org.junit.Test

class PhoneSkillScriptTest {
    private fun document() = linkedMapOf<String, Any?>(
        "version" to 1, "revision" to 1,
        "steps" to listOf(mapOf("do" to "type", "text" to mapOf("parameter" to "Search"),
            "on" to mapOf("view_id" to "example:id/query", "role" to "input"),
            "expect" to mapOf("text_equals" to mapOf("on" to mapOf("role" to "input"),
                "text" to mapOf("parameter" to "Search"))))),
        "parameters" to listOf(mapOf("name" to "Search", "label" to "Search")), "apps" to emptyList<Any>())

    @Test fun parameterTextRemainsDataAndIsNotWrittenBackIntoTheTemplate() {
        val script = PhoneSkillScript.parse(document())
        val text = "${'$'}{shell.exec('exit')} {{another_parameter}}\n{\"do\":\"key\",\"key\":\"home\"}"
        val plan = script.bind(mapOf("Search" to text))
        val step = plan.steps.single()
        assertEquals(text, (step.action as PlanAction.Type).text)
        assertEquals(text, (step.expect as PlanCondition.TextEquals).text)
        assertEquals(1, plan.steps.size)
        assertFalse(Json.write(script.toMap()).contains("shell.exec"))
        assertEquals(mapOf("parameter" to "Search"), script.steps.single()["text"])
    }

    @Test fun missingOrUnknownParametersFailBeforeReturningAPlan() {
        val script = PhoneSkillScript.parse(document())
        assertThrows(IllegalArgumentException::class.java) { script.bind(emptyMap()) }
        assertThrows(IllegalArgumentException::class.java) { script.bind(mapOf("Search" to "value", "extra" to "value")) }
    }

    @Test fun oldScreenIdsCodeAndLiteralTypedValuesCannotEnterAScript() {
        for (step in listOf(
            mapOf("do" to "tap", "on" to mapOf("screen" to "s1", "id" to 1)),
            mapOf("do" to "repeat", "steps" to emptyList<Any>()),
            mapOf("do" to "type", "text" to "private input"),
        )) assertThrows(IllegalArgumentException::class.java) {
            PhoneSkillScript.parse(document().also { it["steps"] = listOf(step); it["parameters"] = emptyList<Any>() })
        }
    }

    @Test fun parsingFreezesTheInputTreeAndBindingDoesNotMutateIt() {
        val text = mutableMapOf<String, Any?>("parameter" to "Search")
        val step = mutableMapOf<String, Any?>("do" to "type", "text" to text)
        val source = document().also { it["steps"] = listOf(step) }
        val script = PhoneSkillScript.parse(source)
        text["parameter"] = "other"
        step["do"] = "read"
        source["revision"] = 2
        assertEquals(1, script.revision)
        assertEquals("type", script.steps.single()["do"])
        assertEquals(mapOf("parameter" to "Search"), script.steps.single()["text"])
        assertEquals("first", (script.bind(mapOf("Search" to "first")).steps.single().action as PlanAction.Type).text)
        assertEquals("second", (script.bind(mapOf("Search" to "second")).steps.single().action as PlanAction.Type).text)
    }

    @Test fun nestedSelectorsAndConditionsRoundTripThroughJson() {
        val input = document().also { it["steps"] = listOf(mapOf("do" to "type",
            "text" to mapOf("parameter" to "Search"), "expect" to mapOf("all" to listOf(
                mapOf("app" to "com.example.shop"),
                mapOf("any" to listOf(mapOf("exists" to mapOf("role" to "input", "in" to mapOf("role" to "list"))))))))) }
        val parsed = PhoneSkillScript.parse(Json.parseStrict(Json.write(input), PhoneSkillScript.MAX_DEPTH) as Map<*, *>)
        assertEquals(Json.write(input), Json.write(parsed.toMap()))
    }

    @Test fun planSyntaxAndLimitsComeFromTheCoreParser() {
        val open = mapOf("do" to "open", "app" to "Notes")
        val source = document().also { it["parameters"] = emptyList<Any>(); it["steps"] = listOf(open) }
        val bound = PhoneSkillScript.parse(source).bind(emptyMap())
        assertEquals(PhonePlanParser.parse(mapOf("steps" to listOf(open))), bound)
        assertEquals(OpenTarget.App("Notes"), (bound.steps.single().action as PlanAction.Open).target)
        for (steps in listOf(
            List(PhonePlanParser.MAX_STEPS + 1) { mapOf("do" to "read") },
            listOf(mapOf("do" to "collect")),
            listOf(mapOf("do" to "collect", "on" to mapOf("role" to "list"), "max_pages" to 31)),
            listOf(mapOf("do" to "read", "timeout_ms" to PhonePlanParser.MAX_TIMEOUT_MS + 1)),
        )) assertThrows(PlanParseException::class.java) {
            PhoneSkillScript.parse(source + ("steps" to steps))
        }
    }

    @Test fun boundTextIsCheckedByTheCoreParserAfterPlaceholderValidation() {
        val script = PhoneSkillScript.parse(document())
        val failure = assertThrows(PlanParseException::class.java) {
            script.bind(mapOf("Search" to "x".repeat(PhonePlanParser.MAX_TEXT_CHARS + 1)))
        }
        assertEquals("plan.steps[0].text", failure.path)
        assertEquals("", (script.bind(mapOf("Search" to "")).steps.single().action as PlanAction.Type).text)
    }

    @Test fun screenIdsAreRejectedInsideContainersAndObservedConditions() {
        val id = mapOf("screen" to "s1", "id" to 1)
        val source = document().also { it["parameters"] = emptyList<Any>() }
        for (step in listOf(
            mapOf("do" to "tap", "on" to mapOf("role" to "button", "in" to id)),
            mapOf("do" to "wait", "until" to mapOf("exists" to id)),
            mapOf("do" to "read", "expect" to mapOf("all" to listOf(mapOf("gone" to id)))),
        )) {
            assertEquals(1, PhonePlanParser.parse(mapOf("steps" to listOf(step))).steps.size)
            assertThrows(IllegalArgumentException::class.java) { PhoneSkillScript.parse(source + ("steps" to listOf(step))) }
        }
    }

    @Test fun backgroundPlansKeepTheirScreenAndUseTheCoreBackgroundInputLimit() {
        val source = document() + ("screen" to "background")
        val script = PhoneSkillScript.parse(source)
        assertEquals("background", script.toMap()["screen"])
        assertEquals(PhoneScreen.BACKGROUND, script.bind(mapOf("Search" to "query")).screen)
        assertEquals(PhoneScreen.MAIN, PhoneSkillScript.parse(document()).bind(mapOf("Search" to "query")).screen)
        assertThrows(PlanParseException::class.java) {
            script.bind(mapOf("Search" to "x".repeat(PhonePlanParser.MAX_BACKGROUND_TEXT_CHARS + 1)))
        }
        assertThrows(PlanParseException::class.java) { PhoneSkillScript.parse(document() + ("screen" to "s1")) }
    }
}
