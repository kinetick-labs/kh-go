package io.github.ccch1mneyyy.dsh_app.phone

import org.junit.Assert.*
import org.junit.Test

class SafetyGateSearchSubmitTest {
    private fun field(name: String? = null, id: String? = null, label: String = "") =
        TargetInfo("s1", 1, "Input box", label, "example.app", "Example", false, false, true,
            viewId = id, inputLabel = name)

    private fun gate(tasks: PhoneTasks = PhoneTasks().apply { begin(); approve("example.app") },
                     policies: PhonePolicies = PhonePolicies()) = SafetyGate({ policies }, tasks, { null })

    @Test fun systemSearchFactRemovesSubmitQuestionsAfterAppConsent() {
        val inputs = listOf(field("Search places"), field("Query"),
            field(id = "example.app:id/query"), field()).map { it.copy(isSearchField = true) }
        val gate = gate()
        val confirmations = inputs.count {
            gate.checkWrite(WriteKind.TYPE, it, it.packageName, it.appLabel,
                typed = "Coffee", submit = true) is SafetyGate.Verdict.Confirm
        }
        assertEquals(0, confirmations)
    }

    @Test fun messagesCommentsAndEnteredSearchWordsStillAsk() {
        val gate = gate()
        for (input in listOf(field("Message"), field("Comment"), field("Search GIFs and type a message"),
            field("Search places"), field(id = "example.app:id/search_query"), field(label = "search for coffee"),
            field(id = "com.search.chat:id/message"), field("Comment", "example.app:id/research_comment"), field())) {
            val verdict = gate.checkWrite(WriteKind.TYPE, input, input.packageName, input.appLabel,
                typed = "Search", submit = true)
            assertTrue(verdict is SafetyGate.Verdict.Confirm)
        }
    }

    @Test fun searchDoesNotSkipFirstAppOrEveryWriteConsent() {
        val search = field("Search").copy(isSearchField = true)
        val unapproved = gate(PhoneTasks().apply { begin() })
        assertTrue(unapproved.checkWrite(WriteKind.TYPE, search, search.packageName, null,
            typed = "Coffee", submit = true) is SafetyGate.Verdict.Confirm)
        val everyWrite = gate(policies = PhonePolicies(confirmEveryWritePackages = listOf("example.app")))
        assertTrue(everyWrite.checkWrite(WriteKind.TYPE, search, search.packageName, null,
            typed = "Coffee", submit = true) is SafetyGate.Verdict.Confirm)
    }

    @Test fun searchDoesNotWaiveSecretOrDeniedApps() {
        val gate = gate()
        val secret = field("Search verification code").copy(isSecretField = true)
        assertEquals("secret-field", (gate.checkWrite(WriteKind.TYPE, secret, "example.app", null,
            typed = "123456", submit = true) as SafetyGate.Verdict.Refuse).rule)
        assertEquals("deny-list", (gate.checkWrite(WriteKind.TYPE, field("Search"), "com.icbc", null,
            typed = "Coffee", submit = true) as SafetyGate.Verdict.Refuse).rule)
    }
}
