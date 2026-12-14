package io.github.ccch1mneyyy.dsh_app.phone.runtime

import io.github.ccch1mneyyy.dsh_app.phone.a11y.*
import org.junit.Assert.*
import org.junit.Test

class PhoneSelectorTest {
    private val frame = Box(0, 0, 400, 800)

    private fun button(text: String, y: Int, viewId: String? = null, desc: String? = null, ref: Int = -1) = UiNode(
        ref = ref, className = "android.widget.Button", text = text, desc = desc, clickable = true,
        viewId = viewId, bounds = Box(10, y, 300, y + 40),
    )

    private fun window(id: Int, vararg children: UiNode) = UiWindow(
        id, WindowKind.APP, "example.app", null, frame, UiNode(bounds = frame, children = children.toList()),
    )

    private fun format(vararg nodes: UiNode) = formatWindows(window(1, *nodes))

    private fun formatWindows(vararg windows: UiWindow) = ScreenFormat.format(
        ScreenInput("s1", "Example", "example.app", frame.width, frame.height, false, windows.toList()),
    )

    private fun row(name: String, y: Int, ref: Int) = UiNode(
        text = name, clickable = true, bounds = Box(0, y, 400, y + 110), children = listOf(
            button("Phone", y + 50, ref = ref),
        ),
    )

    private fun list(vararg children: UiNode) = UiNode(
        className = "android.widget.ListView", bounds = frame, scrollable = true, scroll = Scroll.FORWARD,
        children = children.toList(),
    )

    private fun found(result: SelectorResolution) = result as SelectorResolution.Found

    @Test fun aPartialScreenNeverCountsAnOrdinalFromOnlyTheVisibleMatches() {
        val partial = format(button("Delete", 200, ref = 2), button("Delete", 300, ref = 3))
        val selector = PlanSelector.Literal(text = "Delete", index = 1)
        assertEquals(3, found(PhoneSelector.resolve(selector, partial)).element.ref)
        val result = PhoneSelector.resolve(selector, partial, complete = false) as SelectorResolution.Ambiguous
        assertEquals(2, result.candidates.size)
        assertTrue(result.scope)
    }

    @Test fun aPartialScreenRejectsAnOrdinalEvenWhenOnlyOneMatchIsVisible() {
        val partial = format(button("Delete", 200, ref = 2))
        for (index in listOf(0, 1)) {
            val result = PhoneSelector.resolve(PlanSelector.Literal(text = "Delete", index = index),
                partial, complete = false) as SelectorResolution.Ambiguous
            assertEquals(listOf(1), result.candidates.map { it.id })
        }
        assertEquals(2, found(PhoneSelector.resolve(PlanSelector.Literal(text = "Delete"),
            partial, complete = false)).element.ref)
    }

    @Test fun partialScopeAndWireOrdinalsStayAmbiguous() {
        val partial = format(list(row("Same-name row", 100, 1), row("Same-name row", 300, 2)))
        val scoped = PlanSelector.Literal(text = "Phone", within = PlanSelector.Literal(text = "Same-name row", index = 1))
        assertTrue(PhoneSelector.resolve(scoped, partial, complete = false) is SelectorResolution.Ambiguous)
        val bound = PlanSelector.Literal(text = "Phone", bound = PlanSelector.Literal(text = "Phone", index = 0))
        assertTrue(PhoneSelector.resolve(bound, partial, complete = false) is SelectorResolution.Ambiguous)
    }

    private fun deepRows(tailText: String = "Tail item"): FormattedScreen {
        var child = UiNode(text = tailText, clickable = true, ref = 100, bounds = frame)
        for (id in 12 downTo 1) child = UiNode(text = "Same-name row", clickable = true, ref = id,
            bounds = frame, children = listOf(child))
        return format(child)
    }

    private fun selectorDepth(selector: PlanSelector): Int =
        1 + ((selector as? PlanSelector.Literal)?.within?.let(::selectorDepth) ?: 0)

    private fun parseTap(selector: PlanSelector): PlanSelector =
        (PhonePlanParser.parse(mapOf("steps" to listOf(mapOf("do" to "tap", "on" to selector.toJson()))))
            .steps.single().action as PlanAction.Tap).on

    @Test fun deepNumberedTargetsRemainUniqueAndParseableAsReturnedLiterals() {
        val screen = deepRows()
        for (ref in 1..12) {
            val element = screen.elements.single { it.ref == ref }
            val result = found(PhoneSelector.resolve(PlanSelector.Id("s1", element.id), screen, "s1"))
            assertEquals(ref, result.element.ref)
            assertTrue(selectorDepth(result.resolved) <= PhonePlanParser.MAX_DEPTH)
            val reparsed = parseTap(result.resolved)
            assertEquals(ref, found(PhoneSelector.resolve(reparsed, screen)).element.ref)
        }
    }

    @Test fun numberedContainersShareTheRemainingDepthWithExistingInClauses() {
        val screen = deepRows()
        for (outerDepth in 1 until PhonePlanParser.MAX_DEPTH) {
            val ancestor = screen.elements.single { it.ref == 13 - outerDepth }
            var selector: PlanSelector = PlanSelector.Id("s1", ancestor.id)
            repeat(outerDepth - 1) {
                selector = PlanSelector.Literal(text = "Same-name row", within = selector, index = 0)
            }
            selector = PlanSelector.Literal(text = "Tail item", within = selector)
            val result = found(PhoneSelector.resolve(parseTap(selector), screen, "s1"))
            assertEquals(100, result.element.ref)
            assertTrue(selectorDepth(result.resolved) <= PhonePlanParser.MAX_DEPTH)
            assertEquals(100, found(PhoneSelector.resolve(parseTap(result.resolved), screen)).element.ref)
        }
    }

    @Test fun numberedTargetsWithLongViewIdsStillReturnAUniqueParseableLiteral() {
        val longId = "example.app:id/" + "a".repeat(PhonePlanParser.MAX_SELECTOR_CHARS)
        val screen = format(button("Continue", 100, "$longId.first", ref = 1),
            button("Continue", 200, "$longId.second", ref = 2))
        val element = screen.elements.single { it.ref == 2 }
        val result = found(PhoneSelector.resolve(PlanSelector.Id("s1", element.id), screen, "s1"))
        assertNull(result.resolved.viewId) // Omitting an unrepresentable attribute must not truncate-match it.
        assertEquals(1, result.resolved.index)
        assertEquals(2, found(PhoneSelector.resolve(parseTap(result.resolved), screen)).element.ref)
    }

    @Test fun bindingFreezesTheNumberedScopeBeforeTheLiteralTargetAppears() {
        val reference = deepRows()
        val container = reference.elements.single { it.ref == 12 }
        val selector = PlanSelector.Literal(text = "New item", within = PlanSelector.Id("s1", container.id))
        val bound = checkNotNull(PhoneSelector.bind(selector, "s1", reference))
        assertTrue(selectorDepth(bound) <= PhonePlanParser.MAX_DEPTH)
        assertSame(SelectorResolution.NotFound, PhoneSelector.resolve(bound, reference))
        assertEquals(100, found(PhoneSelector.resolve(parseTap(bound), deepRows("New item"))).element.ref)
        assertNull(PhoneSelector.bind(selector, "s2", reference))
    }

    @Test fun literalPropertiesAreConjoinedAndNeverMatchedSemantically() {
        val screen = format(
            button("Continue", 100, "example.app:id/next", "Next page", ref = 11),
            button("Continue", 200, "example.app:id/other", "Other page", ref = 12),
        )
        val exact = PlanSelector.Literal(text = "Continue", desc = "Next page", viewId = "example.app:id/next", role = "button")
        assertEquals(11, found(PhoneSelector.resolve(exact, screen)).element.ref)
        assertEquals(11, found(PhoneSelector.resolve(exact.copy(role = "Button"), screen)).element.ref)
        for (miss in listOf(
            exact.copy(text = "continue"), exact.copy(text = "Continue"), exact.copy(text = " Continue "),
            exact.copy(desc = "Other page"), exact.copy(viewId = "next"), exact.copy(role = "tab"),
        )) assertSame(SelectorResolution.NotFound, PhoneSelector.resolve(miss, screen))
    }

    @Test fun aDuplicateNeedsAnExplicitZeroBasedIndex() {
        val screen = format(button("Continue", 100, ref = 1), button("Continue", 200, ref = 2))
        val selector = PlanSelector.Literal(text = "Continue")
        val ambiguous = PhoneSelector.resolve(selector, screen) as SelectorResolution.Ambiguous
        assertEquals(listOf(1, 2), ambiguous.candidates.map { it.id })
        assertEquals(listOf("Continue", "Continue"), ambiguous.candidates.map { it.text })
        assertEquals(listOf("button", "button"), ambiguous.candidates.map { it.role })
        assertFalse(ambiguous.scope)
        assertTrue(ambiguous.candidates.all { it.region?.contains("window=w1") == true })
        assertEquals(1, found(PhoneSelector.resolve(selector.copy(index = 0), screen)).element.ref)
        assertEquals(2, found(PhoneSelector.resolve(selector.copy(index = 1), screen)).element.ref)
        assertSame(SelectorResolution.NotFound, PhoneSelector.resolve(selector.copy(index = 2), screen))
    }

    @Test fun rowAndListScopesUseTheFormattedStructure() {
        val screen = format(list(row("Science Park store", 100, 11), row("Train Station store", 300, 22)))
        val selector = PlanSelector.Literal(text = "Phone", within = PlanSelector.Literal(text = "Train Station store"))
        assertEquals(22, found(PhoneSelector.resolve(selector, screen)).element.ref)
        val scopedByList = PlanSelector.Literal(text = "Phone", within = PlanSelector.Literal(role = "list"), index = 1)
        assertEquals(22, found(PhoneSelector.resolve(scopedByList, screen)).element.ref)
        val ambiguous = PhoneSelector.resolve(PlanSelector.Literal(text = "Phone"), screen) as SelectorResolution.Ambiguous
        assertTrue(ambiguous.candidates[0].region!!.contains("row=Science Park Store"))
        assertTrue(ambiguous.candidates[1].region!!.contains("row=Train Station Store"))
    }

    @Test fun ambiguousOrMissingContainersAreNotPooled() {
        val screen = format(list(row("Same-name shop", 100, 11), row("Same-name shop", 300, 22)))
        val selector = PlanSelector.Literal(text = "Phone", within = PlanSelector.Literal(text = "Same-name shop"))
        val result = PhoneSelector.resolve(selector, screen) as SelectorResolution.Ambiguous
        assertTrue(result.scope)
        assertEquals(listOf("Same-name shop", "Same-name shop"), result.candidates.map { it.text })
        assertSame(SelectorResolution.NotFound,
            PhoneSelector.resolve(selector.copy(within = PlanSelector.Literal(text = "Closed store")), screen))
    }

    @Test fun scopeCanFollowNestedListAndRowAncestors() {
        val nested = UiNode(text = "Outer card", clickable = true, bounds = frame, children = listOf(
            list(row("Inner card", 100, 44)),
        ))
        val screen = format(nested)
        val selector = PlanSelector.Literal(text = "Phone", within = PlanSelector.Literal(text = "Outer card"))
        assertEquals(44, found(PhoneSelector.resolve(selector, screen)).element.ref)
    }

    @Test fun numberedTargetsBindToRowLabelsBeforeCurrentPositionsAreResolved() {
        val previous = format(list(row("Science Park store", 100, 11), row("Train Station store", 300, 22)))
        val oldElement = previous.elements.single { it.ref == 22 }
        val current = format(list(row("Train Station store", 100, 77), row("Science Park store", 300, 88)))
        val result = found(PhoneSelector.resolve(PlanSelector.Id("s7", oldElement.id), current, "s7", previous))
        assertEquals(77, result.element.ref)
        assertEquals("Phone", result.resolved.text)
        assertEquals("button", result.resolved.role)
        val container = result.resolved.within as PlanSelector.Literal
        assertEquals("Train Station store", container.text)
        assertNull(result.resolved.index)
        assertEquals(77, found(PhoneSelector.resolve(result.resolved, current)).element.ref)
    }

    @Test fun aNumberedContainerAlsoBecomesLiteral() {
        val screen = format(list(row("Science Park store", 100, 11), row("Train Station store", 300, 22)))
        val container = screen.elements.single { it.label == "Science Park store" }
        val selector = PlanSelector.Literal(text = "Phone", within = PlanSelector.Id("s7", container.id))
        val result = found(PhoneSelector.resolve(selector, screen, "s7"))
        assertEquals(11, result.element.ref)
        assertTrue(result.resolved.within is PlanSelector.Literal)
    }

    @Test fun duplicateNumberedTargetsUseAnIndexOnlyWhenLabelsAndStructureCannotSeparateThem() {
        val screen = format(button("Continue", 100, ref = 1), button("Continue", 200, ref = 2))
        for (element in screen.elements) {
            val resolved = found(PhoneSelector.resolve(PlanSelector.Id("s7", element.id), screen, "s7"))
            assertEquals(element.id, resolved.element.id)
            assertEquals(element.id - 1, resolved.resolved.index)
            assertEquals(element.id, found(PhoneSelector.resolve(resolved.resolved, screen)).element.id)
        }
    }

    @Test fun staleUnknownOrReusedNumbersNeverAddressTheCurrentNumber() {
        val previous = format(button("Continue", 100))
        val current = format(button("Pay", 100))
        assertSame(SelectorResolution.NotFound, PhoneSelector.resolve(PlanSelector.Id("s6", 1), current, "s7", previous))
        assertSame(SelectorResolution.NotFound, PhoneSelector.resolve(PlanSelector.Id("s7", 9), current, "s7", previous))
        assertSame(SelectorResolution.NotFound, PhoneSelector.resolve(PlanSelector.Id("s7", 1), current, "s7", previous))
        assertSame(SelectorResolution.NotFound, PhoneSelector.resolve(PlanSelector.Id("s7", 1), previous))
    }

    @Test fun aNewDuplicateInTheCurrentScreenStopsAnOriginallyUniqueNumberedTarget() {
        val previous = format(button("Continue", 100))
        val current = format(button("Continue", 100), button("Continue", 200))
        assertTrue(PhoneSelector.resolve(PlanSelector.Id("s7", 1), current, "s7", previous) is SelectorResolution.Ambiguous)
    }

    @Test fun popupAndMainWindowDuplicatesRemainAmbiguous() {
        val screen = formatWindows(
            window(2, button("Continue", 300, ref = 20)),
            window(1, button("Continue", 100, ref = 10)),
        )
        val result = PhoneSelector.resolve(PlanSelector.Literal(text = "Continue"), screen) as SelectorResolution.Ambiguous
        assertEquals(2, result.candidates.size)
        assertEquals(listOf("window=w2", "window=w1"), result.candidates.map { it.region })
        val first = found(PhoneSelector.resolve(PlanSelector.Id("s1", 1), screen, "s1"))
        assertEquals(2, first.element.windowId)
        assertEquals(0, first.resolved.index)
    }

    @Test fun aScopeNeverCrossesWindows() {
        val screen = formatWindows(window(2, button("Phone", 100)), window(1, row("Science Park store", 300, 12)))
        val selector = PlanSelector.Literal(text = "Phone", within = PlanSelector.Literal(text = "Science Park store"))
        assertEquals(12, found(PhoneSelector.resolve(selector, screen)).element.ref)
    }

    @Test fun textNamesInputsWithoutSearchingTheirCurrentContents() {
        val screen = format(UiNode(className = "android.widget.EditText", hint = "Search", text = "Headphones",
            editable = true, bounds = Box(0, 100, 400, 150)))
        assertTrue(PhoneSelector.resolve(PlanSelector.Literal(text = "Search", role = "input"), screen) is SelectorResolution.Found)
        assertSame(SelectorResolution.NotFound, PhoneSelector.resolve(PlanSelector.Literal(text = "Headphones"), screen))
    }

    @Test fun descriptionsRemainMaskedAndDoNotChangeTheScreenText() {
        val plain = format(button("Account", 100))
        val described = format(button("Account", 100, desc = "\nBank card 4111 1111 1111 1111\t"))
        assertEquals(plain.text, described.text)
        assertEquals("Bank card «Bank card ****1111»", described.elements.single().description)
        assertSame(SelectorResolution.NotFound,
            PhoneSelector.resolve(PlanSelector.Literal(desc = "Bank card 4111 1111 1111 1111"), described))
        assertTrue(PhoneSelector.resolve(PlanSelector.Literal(desc = "Bank card «Bank card ****1111»"), described) is SelectorResolution.Found)
    }

    @Test fun inputValueIsIndependentFromItsNameAndKeepsReadableTextBeyondTheLabelBudget() {
        val text = "Paragraph\n" + "Content".repeat(200)
        val screen = format(UiNode(className = "android.widget.EditText", hint = "Body", text = text,
            editable = true, focused = true, bounds = Box(0, 100, 400, 150)))
        val input = screen.elements.single()
        assertEquals("Body", input.label)
        assertEquals("Paragraph " + "Content".repeat(200), input.value)
        assertTrue(input.focused)
        assertTrue(input.value!!.length > ScreenFormat.FULL_CAP)
    }

    @Test fun onlyAnObservedHintEstablishesAnEmptyInputValue() {
        val hint = format(UiNode(className = "android.widget.EditText", text = "Search", showingHint = true,
            editable = true, bounds = Box(0, 100, 400, 150))).elements.single()
        assertEquals("", hint.value)
        for (text in listOf(null, "", "  ")) {
            val unknown = format(UiNode(className = "android.widget.EditText", text = text, hint = "Search",
                editable = true, bounds = Box(0, 100, 400, 150))).elements.single()
            assertNull(unknown.value)
        }
    }

    @Test fun secretInputsNeverExposeValuesIncludingWhenAHintIsShown() {
        for (showingHint in listOf(false, true)) {
            val screen = format(
                UiNode(className = "android.widget.EditText", text = "private-password", hint = "Password",
                    showingHint = showingHint, editable = true, password = true, bounds = Box(0, 100, 400, 150)),
                UiNode(className = "android.widget.EditText", text = "123456", hint = "Verification code",
                    showingHint = showingHint, editable = true, bounds = Box(0, 200, 400, 250)),
            )
            assertTrue(screen.elements.all { it.value == null })
            assertFalse(screen.text.contains("private-password"))
            assertFalse(screen.text.contains("123456"))
        }
    }

    @Test fun readableInputValuesUseTheSameMaskAsTheScreen() {
        val screen = format(UiNode(className = "android.widget.EditText", text = "4111 1111 1111 1111",
            hint = "Card number", editable = true, bounds = Box(0, 100, 400, 150)))
        assertEquals("«Bank card ****1111»", screen.elements.single().value)
        assertFalse(screen.text.contains("4111 1111 1111 1111"))
    }

    @Test fun focusAndInputContentAreNotInferredFromNonInputNodes() {
        val screen = format(
            UiNode(text = "Menu", clickable = true, focused = true, bounds = Box(0, 100, 400, 150)),
            UiNode(className = "android.widget.EditText", hint = "Search", text = "Headphones", editable = true,
                bounds = Box(0, 200, 400, 250)),
        )
        assertFalse(screen.elements.first().focused)
        assertNull(screen.elements.first().value)
        assertFalse(screen.elements.last().focused)
    }
}
