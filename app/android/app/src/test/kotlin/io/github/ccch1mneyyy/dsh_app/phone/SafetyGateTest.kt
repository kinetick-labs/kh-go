package io.github.ccch1mneyyy.dsh_app.phone

import org.junit.Assert.*
import org.junit.Test

class SafetyGateTest {
    private fun target(label: String = "Open", password: Boolean = false, secret: Boolean = false) =
        TargetInfo("s1", 1, "Button", label, "example.app", "Example", password, secret, password || secret)

    @Test fun anUnverifiedSensitiveWriteNeedsNewConsentForTheSameOperationAndApp() {
        val policy = PhonePolicies(confirmMode = ConfirmMode.ALWAYS)
        val tasks = PhoneTasks().apply { begin() }
        val gate = SafetyGate({ policy }, tasks, { null })
        val pkg = "example.app"
        for ((first, retry) in listOf("Send" to "Send", "Pay" to "Pay", "Delete" to "Delete")) {
            val owner = checkNotNull(tasks.activeOwner())
            val attempted = tasks.operatorRetry(owner)
            assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target(first), pkg, null,
                retryConsent = attempted::needsConfirmation))
            attempted.enterDriver()
            attempted.conclude(verified = false, uncertain = true)
            val recovery = tasks.operatorRetry(owner)
            val verdict = gate.checkWrite(WriteKind.TAP, target(retry), pkg, null,
                retryConsent = recovery::needsConfirmation) as SafetyGate.Verdict.Confirm
            assertTrue(verdict.onlyOnce)
            assertFalse(verdict.request.allowRound)
            assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target("Open"), pkg, null,
                retryConsent = recovery::needsConfirmation))
            assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target(first), "different.app", null,
                retryConsent = recovery::needsConfirmation))
        }
    }

    @Test fun anUnverifiedOperationKeepsItsConsentBoundaryAcrossNativeLabelsAndIds() {
        val pkg = "example.app"
        fun icon(id: String) = target("").copy(viewId = "$pkg:id/btn_$id")
        for ((first, aliases) in listOf(
            "Buy" to listOf(icon("buy"), target("Purchase")),
            "Place order" to listOf(target("Place order")),
            "Checkout" to listOf(icon("checkout")),
            "Publish" to listOf(icon("publish"), target("Post")),
            "Transfer" to listOf(icon("transfer")),
            "Send red packet" to listOf(target("Send red packet")),
            "Put money in red envelope" to listOf(target("Put money in red envelope")),
            "Clear" to listOf(target("Clear all")),
            "Uninstall" to listOf(icon("uninstall")),
            "Log out" to listOf(icon("unregister")),
            "Log out" to listOf(icon("logout"), icon("signout"), target("Log out"), target("Sign out")),
            "Authorize" to listOf(icon("authorize")),
            "Call" to listOf(icon("dial"), target("Call")),
        )) {
            for (alias in aliases) {
                val tasks = PhoneTasks().apply { begin() }
                val owner = checkNotNull(tasks.activeOwner())
                val gate = SafetyGate({ PhonePolicies(confirmMode = ConfirmMode.ALWAYS) }, tasks, { null })
                val firstWrite = tasks.operatorRetry(owner)
                assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target(first), pkg, null,
                    retryConsent = firstWrite::needsConfirmation))
                firstWrite.enterDriver()
                firstWrite.conclude(verified = false, uncertain = true)

                val recovery = tasks.operatorRetry(owner)
                val differentOperation = when (first) {
                    "Buy" -> "Place order"
                    "Place order" -> "Checkout"
                    "Checkout" -> "Pay"
                    "Send red packet" -> "Put money in red envelope"
                    "Put money in red envelope" -> "Send red packet"
                    "Publish" -> "Send"
                    "Clear" -> "Delete"
                    "Log out" -> "Log out"
                    "Log out" -> "Log out"
                    else -> "Pay"
                }
                assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target(differentOperation), pkg, null,
                    retryConsent = recovery::needsConfirmation))
                val verdict = gate.checkWrite(WriteKind.TAP, alias, pkg, null,
                    retryConsent = recovery::needsConfirmation) as SafetyGate.Verdict.Confirm
                assertTrue(verdict.onlyOnce)
                assertFalse(verdict.request.allowRound)
                recovery.enterDriver()
                recovery.conclude(verified = true, uncertain = false)
                assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target(first), pkg, null,
                    retryConsent = tasks.operatorRetry(owner)::needsConfirmation))
            }
        }
    }

    @Test fun aRepeatedNativeCheckCannotSettleOrReplaceANewerWrite() {
        val pkg = "example.app"
        for (existingOnly in listOf(false, true)) for (initiallyPending in listOf(false, true)) {
            for (verified in listOf(false, true)) {
                val tasks = PhoneTasks().apply { begin() }
                val owner = checkNotNull(tasks.activeOwner())
                val gate = SafetyGate({ PhonePolicies(confirmMode = ConfirmMode.ALWAYS) }, tasks, { null })
                fun check(retry: OperatorWriteRetry) = gate.checkWrite(WriteKind.TAP, target("Send"), pkg, null,
                    retryConsent = retry::needsConfirmation) is SafetyGate.Verdict.Confirm
                if (initiallyPending) {
                    tasks.operatorRetry(owner).apply {
                        assertFalse(check(this))
                        enterDriver()
                        conclude(verified = false, uncertain = true)
                    }
                }
                val earlier = tasks.operatorRetry(owner, existingOnly)
                assertEquals(initiallyPending, check(earlier))
                earlier.enterDriver()
                val newer = tasks.operatorRetry(owner)
                assertEquals(initiallyPending, check(newer))
                newer.enterDriver()
                newer.conclude(verified = false, uncertain = true)

                // The same admission sees the new requirement during its live policy recheck.
                assertTrue(check(earlier))
                earlier.conclude(verified = verified, uncertain = !verified)
                val scenario = "direct=$existingOnly initial=$initiallyPending verified=$verified"
                assertTrue(scenario, check(tasks.operatorRetry(owner)))
                newer.conclude(verified = true, uncertain = false)
                assertFalse(scenario, check(tasks.operatorRetry(owner)))
            }
        }
    }

    @Test fun aNewNativeAdmissionCannotClearAnotherTasksUncertainWrite() {
        val tasks = PhoneTasks()
        tasks.begin()
        val first = checkNotNull(tasks.activeOwner())
        val firstWrite = tasks.operatorRetry(first)
        assertFalse(firstWrite.needsConfirmation("app", "Send"))
        firstWrite.enterDriver()
        firstWrite.conclude(verified = false, uncertain = true)
        assertTrue(tasks.operatorRetry(first).needsConfirmation("app", "Send"))
        tasks.finish()
        tasks.begin()
        val second = checkNotNull(tasks.activeOwner())
        val secondWrite = tasks.operatorRetry(second)
        assertFalse(secondWrite.needsConfirmation("app", "Send"))
        secondWrite.enterDriver()
        secondWrite.conclude(verified = false, uncertain = true)
        firstWrite.conclude(verified = true, uncertain = false)
        assertTrue(tasks.operatorRetry(second).needsConfirmation("app", "Send"))
        secondWrite.conclude(verified = true, uncertain = false)
        assertFalse(tasks.operatorRetry(second).needsConfirmation("app", "Send"))
    }

    @Test fun aDriverPreflightCannotReserveOrEraseAMatchedEarlierWrite() {
        val tasks = PhoneTasks().apply { begin() }
        val owner = checkNotNull(tasks.activeOwner())
        fun refused() {
            val write = tasks.operatorRetry(owner)
            write.needsConfirmation("app", "Send")
            write.enterDriver()
            write.driverReturned(ActionResult(false, "changed target", targetMatchRefused = true))
            write.conclude(verified = false, uncertain = true)
        }
        refused()
        assertFalse(tasks.operatorRetry(owner).needsConfirmation("app", "Send"))
        val earlier = tasks.operatorRetry(owner)
        earlier.needsConfirmation("app", "Send")
        earlier.enterDriver()
        earlier.conclude(verified = false, uncertain = true)
        refused()
        assertTrue(tasks.operatorRetry(owner).needsConfirmation("app", "Send"))
    }

    @Test fun hardRulesRefuseWhileLockedEvenWhenConfirmationsAreWaived() {
        for (mode in listOf(ConfirmMode.ASK, ConfirmMode.ALWAYS)) {
            val gate = SafetyGate({ PhonePolicies(confirmMode = mode) }, PhoneTasks(), { null })
            fun rule(pkg: String, target: TargetInfo = target()) =
                (gate.checkWrite(WriteKind.TAP, target, pkg, null) as SafetyGate.Verdict.Refuse).rule
            assertEquals("deny-list", rule("com.icbc"))
            assertEquals("own-app", rule(SafetyRules.OWN_PACKAGE))
            assertEquals("system-page", rule("com.android.settings"))
            assertEquals("secret-field", rule("example.app", target(password = true)))
            assertEquals("secret-field", rule("example.app", target(secret = true)))
            assertEquals("deny-list", gate.checkRead("com.icbc", null)?.rule)
            assertEquals("own-app", gate.checkRead(SafetyRules.OWN_PACKAGE, null)?.rule)
            assertEquals("own-app", gate.checkOpen(SafetyRules.OWN_PACKAGE, null)?.rule)
        }
    }

    @Test fun eachLiftedRuleLetsOnlyItsOwnKindThrough() {
        val all = PhoneUnlocks(systemPages = true, secretFields = true, ownApp = true)
        for (mode in listOf(ConfirmMode.ASK, ConfirmMode.ALWAYS)) {
            fun gate(unlocks: PhoneUnlocks) = SafetyGate({ PhonePolicies(confirmMode = mode, unlocks = unlocks) }, PhoneTasks(), { null })
            fun verdict(unlocks: PhoneUnlocks, pkg: String, target: TargetInfo = target()) =
                gate(unlocks).checkWrite(WriteKind.TAP, target, pkg, null)
            fun refused(v: SafetyGate.Verdict) = (v as? SafetyGate.Verdict.Refuse)?.rule

            // System pages: through once lifted (asked like any app in ASK, straight in ALWAYS).
            assertNull(refused(verdict(PhoneUnlocks(systemPages = true), "com.android.settings")))
            assertNull(refused(verdict(PhoneUnlocks(systemPages = true), "com.android.systemui")))
            assertEquals("secret-field", refused(verdict(PhoneUnlocks(systemPages = true), "example.app", target(password = true))))
            assertEquals("own-app", refused(verdict(PhoneUnlocks(systemPages = true), SafetyRules.OWN_PACKAGE)))

            // Password and code fields.
            for (t in listOf(target(password = true), target(secret = true))) {
                assertNull(refused(verdict(PhoneUnlocks(secretFields = true), "example.app", t)))
            }
            assertEquals("system-page", refused(verdict(PhoneUnlocks(secretFields = true), "com.android.settings")))

            // The own-app setting permits reading and opening. Model writes still stop.
            val own = gate(PhoneUnlocks(ownApp = true))
            assertEquals("own-app", refused(own.checkWrite(WriteKind.TAP, target(), SafetyRules.OWN_PACKAGE, null)))
            assertNull(own.checkRead(SafetyRules.OWN_PACKAGE, null))
            assertNull(own.checkOpen(SafetyRules.OWN_PACKAGE, null))
            val screen = ScreenSnapshot("s1", "Conversation list", "KH Go", SafetyRules.OWN_PACKAGE)
            assertSame(screen, own.filterScreen(screen))
            assertEquals("system-page", refused(own.checkWrite(WriteKind.TAP, target(), "com.android.settings", null)))

            // The Do not touch list is the person's own list, not one of these: it still refuses.
            assertEquals("deny-list", refused(verdict(all, "com.icbc")))
            assertEquals("deny-list", gate(all).checkRead("com.icbc", null)?.rule)
            if (mode == ConfirmMode.ALWAYS) {
                assertSame(SafetyGate.Verdict.Allow, verdict(all, "com.android.settings"))
                assertSame(SafetyGate.Verdict.Allow, verdict(all, "example.app", target(password = true)))
            }
        }
    }

    @Test fun ownReadUnlockCoversBothPackageIdentitiesAndKeepsExplicitDenials() {
        val canonical = "example.reader"
        val installed = "example.reader.staging"
        val ordinary = "example.reader.other"
        var policy = PhonePolicies()
        val gate = SafetyGate({ policy }, PhoneTasks(), { null }, ownPackage = canonical, installedPackage = installed)
        val page = ScreenSnapshot("s1", "test fixture", null, ordinary)

        for (pkg in listOf(canonical, installed)) {
            policy = PhonePolicies()
            assertEquals("own-app", gate.checkRead(pkg, null)?.rule)
            assertEquals("own-app", gate.checkOpen(pkg, null)?.rule)
            assertEquals(SafetyGate.OWN_APP, gate.filterScreen(page.copy(packageName = pkg)).text.lineSequence().last())
            assertEquals(SafetyGate.OWN_APP, gate.filterScreen(page.copy(readPackages = setOf(pkg))).text.lineSequence().last())
            assertSame(page, gate.filterScreen(page))

            val withImage = page.copy(image = byteArrayOf(1), imageReadPackages = setOf(pkg))
            val filtered = gate.filterScreen(withImage)
            assertNull(filtered.image)
            assertTrue(filtered.text.startsWith(page.text))

            policy = policy.copy(denyPackages = listOf(pkg))
            assertEquals("own-app", gate.checkRead(pkg, null)?.rule)
            assertEquals("own-app", gate.checkOpen(pkg, null)?.rule)
            policy = policy.copy(unlocks = PhoneUnlocks(ownApp = true))
            assertEquals("deny-list", gate.checkRead(pkg, null)?.rule)
            assertEquals("deny-list", gate.checkOpen(pkg, null)?.rule)
            assertEquals(SafetyGate.denied(pkg), gate.filterScreen(page.copy(readPackages = setOf(pkg))).text.lineSequence().last())

            policy = policy.copy(denyPackages = emptyList())
            assertNull(gate.checkRead(pkg, null))
            assertNull(gate.checkOpen(pkg, null))
            val ownPage = page.copy(packageName = pkg, readPackages = setOf(pkg))
            assertSame(ownPage, gate.filterScreen(ownPage))
        }
    }

    @Test fun aSecretTypedOnceAllowedIsMaskedInItsConfirmation() {
        val tasks = PhoneTasks()
        tasks.begin()
        val gate = SafetyGate({ PhonePolicies(unlocks = PhoneUnlocks(secretFields = true)) }, tasks, { null })
        val field = TargetInfo("s1", 2, "Input box", "Payment password", "example.app", "Example", true, true, true)
        val v = gate.checkWrite(WriteKind.TYPE, field, "example.app", "Example", typed = "135790", submit = true) as SafetyGate.Verdict.Confirm
        assertFalse(v.request.sentence.contains("135790"))
        assertTrue(v.request.sentence.contains(SafetyRules.MASK))
    }

    @Test fun unlocksReadAsOffUnlessStoredAsTrue() {
        assertFalse(PhonePolicies().unlocks.any)
        assertFalse(PhonePolicies.fromMap(null).unlocks.any)
        assertFalse(PhonePolicies.fromMap(mapOf("unlocks" to "yes")).unlocks.any)
        val odd = PhonePolicies.fromMap(mapOf("unlocks" to mapOf("systemPages" to "true", "secretFields" to 1, "ownApp" to null)))
        assertEquals(PhoneUnlocks(), odd.unlocks)
        // A partial update keeps what it doesn't name, the other way round too.
        val one = PhonePolicies.fromMap(mapOf("unlocks" to mapOf("secretFields" to true)))
        assertEquals(PhoneUnlocks(secretFields = true), one.unlocks)
        val both = PhonePolicies.fromMap(mapOf("unlocks" to mapOf("ownApp" to true)), base = one)
        assertEquals(PhoneUnlocks(secretFields = true, ownApp = true), both.unlocks)
        val off = PhonePolicies.fromMap(mapOf("unlocks" to mapOf("secretFields" to false)), base = both)
        assertEquals(PhoneUnlocks(ownApp = true), off.unlocks)
        // Other settings leave them alone, and they leave the others alone.
        assertEquals(both.unlocks, PhonePolicies.fromMap(mapOf("confirmMode" to "always"), base = both).unlocks)
        assertEquals(both.denyPackages, PhonePolicies.fromMap(mapOf("unlocks" to mapOf("ownApp" to false)), base = both).denyPackages)
        // Stored and read back as written.
        val stored = Json.parse(Json.write(both.toMap())) as Map<*, *>
        assertEquals(both, PhonePolicies.fromMap(stored))
    }

    @Test fun liftingARuleIsRefusedWhileAnyTaskMayActButTighteningNeverIs() {
        val base = PhonePolicies(unlocks = PhoneUnlocks(ownApp = true))
        val lift = mapOf("unlocks" to mapOf("secretFields" to true))
        assertNull(PhonePolicies.update(lift, base) { true })
        assertEquals(PhoneUnlocks(secretFields = true, ownApp = true), PhonePolicies.update(lift, base) { false }!!.unlocks)
        assertNull(PhonePolicies.update(mapOf("unlocks" to mapOf("ownApp" to false, "systemPages" to true)), base) { true })
        var asked = false
        val busy = { asked = true; true }
        assertEquals(PhoneUnlocks(), PhonePolicies.update(mapOf("unlocks" to mapOf("ownApp" to false)), base, busy)!!.unlocks)
        assertEquals(base.unlocks, PhonePolicies.update(mapOf("unlocks" to mapOf("ownApp" to true)), base, busy)!!.unlocks)
        assertEquals(listOf("a.b"), PhonePolicies.update(mapOf("denyPackages" to listOf("a.b")), base, busy)!!.denyPackages)
        assertFalse(asked)
    }

    @Test fun handoffCauseComesOnlyFromHardRefusals() {
        assertEquals(HandoffCause.SECRET, HandoffCause.ofDecision("refused:secret-field"))
        assertEquals(HandoffCause.SYSTEM, HandoffCause.ofDecision("refused:system-page"))
        assertEquals(HandoffCause.DENY_LIST, HandoffCause.ofDecision("refused:deny-list"))
        for (d in listOf(null, "ok", "denied", "refused:no-gate", "refused:own-app", "secret-field")) {
            assertNull(d, HandoffCause.ofDecision(d))
        }
    }

    @Test fun firstAppSensitiveWordsAndWechatRequireConfirmation() {
        val tasks = PhoneTasks()
        tasks.begin()
        val gate = SafetyGate({ PhonePolicies() }, tasks, { null })
        fun confirm(pkg: String, target: TargetInfo = target()) =
            gate.checkWrite(WriteKind.TAP, target, pkg, null) as SafetyGate.Verdict.Confirm
        assertEquals("first-in-app", confirm("example.app").reason)
        tasks.approve("example.app")
        assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target(), "example.app", null))
        assertTrue(confirm("example.app", target("Send")).reason.startsWith("sensitive:"))
        tasks.approve("com.tencent.mm")
        repeat(2) { assertEquals("every-write", confirm("com.tencent.mm").reason) }
    }

    @Test fun missingUserGateRefusesInsteadOfApproving() {
        val gate = SafetyGate({ PhonePolicies() }, PhoneTasks(), { null })
        val verdict = gate.checkWrite(WriteKind.TAP, target(), "example.app", null)
        val result = gate.resolve(verdict, SerialWorker.Scope()) as SafetyGate.Result.No
        assertEquals("refused:no-gate", result.decision)
        assertEquals(PhoneTasks.NO_CONFIRM_MESSAGE + "。", result.message)
    }

    @Test fun roundGrantAnswersOnlyTheSameAppAndKind() {
        val tasks = PhoneTasks()
        val owner = (tasks.begin() as PhoneTasks.Begin.Go).owner
        val gate = SafetyGate({ PhonePolicies() }, tasks, {
            object : UserGate {
                override fun confirm(request: ConfirmRequest): Decision {
                    assertEquals(owner.taskId, checkNotNull(request.owner).taskId)
                    return Decision.ALLOW_APP_FOR_TASK
                }
                override fun handoff(reason: String, timeoutMs: Long) = error("unexpected handoff")
                override fun status(text: String?) {}
            }
        })
        val first = gate.checkWrite(WriteKind.TAP, target("Send"), "example.app", "Example") as SafetyGate.Verdict.Confirm
        assertTrue(first.reason.startsWith("sensitive:"))
        assertEquals("confirmed-app", (gate.resolve(first, SerialWorker.Scope(), owner) as SafetyGate.Result.Go).decision)
        assertTrue(tasks.hasGrant("example.app", first.reason))
        // Don't ask again this round for the same action in the same app.
        assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target("Send"), "example.app", "Example"))
        // Same category but another app, or same app but another action category, still requires asking.
        assertTrue(gate.checkWrite(WriteKind.TAP, target("Send"), "other.app", "Other") is SafetyGate.Verdict.Confirm)
        assertTrue(gate.checkWrite(WriteKind.TAP, target("Delete"), "example.app", "Example") is SafetyGate.Verdict.Confirm)
        // The next round is a new task: ask again.
        tasks.endTask(); tasks.begin()
        assertTrue(gate.checkWrite(WriteKind.TAP, target("Send"), "example.app", "Example") is SafetyGate.Verdict.Confirm)
    }

    @Test fun alwaysAllowAnswersOrdinaryQuestionsButKeepsHardRulesAndCoordinates() {
        val tasks = PhoneTasks().apply { begin() }
        val pkg = "example.app"
        val gate = SafetyGate({ PhonePolicies(alwaysAllowEnabled = true, alwaysAllowPackages = listOf(pkg)) },
            tasks, { null })
        fun ruleOf(verdict: SafetyGate.Verdict) = (verdict as? SafetyGate.Verdict.Refuse)?.rule
        // Normal first questions and sensitive words pass through directly.
        assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target("Open"), pkg, "Example"))
        assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target("Send"), pkg, "Example"))
        // Hard rules are not bypassed by always-allow.
        assertEquals("deny-list", ruleOf(gate.checkWrite(WriteKind.TAP, target(), SafetyRules.DEFAULT_DENY.first(), null)))
        assertEquals("system-page", ruleOf(gate.checkWrite(WriteKind.TAP, target(), "com.android.settings", null)))
        assertEquals("secret-field", ruleOf(gate.checkWrite(WriteKind.TAP, target(password = true), pkg, "Example")))
        // Apps not on the list still need to ask.
        assertTrue(gate.checkWrite(WriteKind.TAP, target("Open"), "other.app", "Other") is SafetyGate.Verdict.Confirm)
        // The list has no effect when the switch is off.
        val off = SafetyGate({ PhonePolicies(alwaysAllowEnabled = false, alwaysAllowPackages = listOf(pkg)) },
            tasks, { null })
        assertTrue(off.checkWrite(WriteKind.TAP, target("Send"), pkg, "Example") is SafetyGate.Verdict.Confirm)
        // tap_xy keeps its own confirmation and is not affected by always allow.
        assertTrue(gate.checkWrite(WriteKind.TAP_XY, null, pkg, "Example", point = 1 to 2,
            coordinate = PhoneAction.TapXY("s1", 1, 2)) is SafetyGate.Verdict.Confirm)
    }

    @Test fun filtersSensitiveImagesWithoutChangingOrdinaryScreens() {
        val gate = SafetyGate({ PhonePolicies() }, PhoneTasks(), { null })
        val plain = ScreenSnapshot("b1", "ordinary", "Example", "example.app", image = byteArrayOf(1, 2), imageMime = "image/png")
        assertSame(plain, gate.filterScreen(plain))
        for (text in listOf("«Bank card ****1234»", "«ID card ****1234»")) {
            val filtered = gate.filterScreen(plain.copy(text = text))
            assertNull(filtered.image)
            assertNull(filtered.imageMime)
            assertTrue(filtered.text.startsWith(text))
            assertTrue(filtered.text.length > text.length)
        }
        val refused = gate.filterScreen(plain.copy(packageName = SafetyRules.OWN_PACKAGE))
        assertNull(refused.image)
        assertFalse(refused.text.contains("ordinary"))
        val secure = gate.filterScreen(plain.copy(hidden = true))
        assertNull(secure.image)
        assertFalse(secure.text.contains("ordinary"))
    }
    @Test fun unknownCoordinatesAndLongSwipeHonorTaskAndGlobalWaivers() {
        for (mode in ConfirmMode.entries) {
            val tasks = PhoneTasks().apply { begin(); waive() }
            val gate = SafetyGate({ PhonePolicies(confirmMode = mode) }, tasks, { null })
            for (gesture in listOf(PhoneAction.CoordinateGesture.LONG, PhoneAction.CoordinateGesture.SWIPE)) {
                val action = PhoneAction.TapXY("s1", 10, 20, gesture, 30, 40, 400)
                repeat(2) {
                    val verdict = gate.checkWrite(WriteKind.TAP_XY, null, "example.app", "Example",
                        point = 10 to 20, coordinate = action)
                    if (mode == ConfirmMode.ASK) {
                        val question = verdict as SafetyGate.Verdict.Confirm
                        assertFalse(question.request.firstInApp)
                        assertTrue(question.request.allowRound)
                    } else assertSame(SafetyGate.Verdict.Allow, verdict)
                }
            }
            // Same-app/action authorization under ASK still does not replace coordinate confirmation; TASK / ALWAYS no-confirmation still applies as usual.
            val owner = tasks.activeOwner()!!
            assertTrue(tasks.confirmIfCurrent(owner, pkg = "example.app",
                grant = PhoneTasks.grantKey("example.app", "tap_xy")))
            assertEquals(mode == ConfirmMode.ASK, gate.checkWrite(WriteKind.TAP_XY, null, "example.app", "Example",
                point = 10 to 20, coordinate = PhoneAction.TapXY("s1", 10, 20,
                    PhoneAction.CoordinateGesture.LONG, 30, 40, 400)) is SafetyGate.Verdict.Confirm)
        }
    }

    @Test fun backgroundCoordinatesHonorWaiversButKeepHardRules() {
        for (mode in ConfirmMode.entries) {
            val tasks = PhoneTasks().apply { begin(); waive(); approve("example.app") }
            val gate = SafetyGate({ PhonePolicies(confirmMode = mode) }, tasks, { null })
            for (gesture in PhoneAction.CoordinateGesture.entries) {
                val action = PhoneAction.TapXY("b1", 10, 20, gesture, 30, 40, 400)
                repeat(2) {
                    val verdict = gate.checkWrite(WriteKind.TAP_XY, null, "example.app", "Example",
                        point = 10 to 20, coordinate = action, screen = PhoneScreen.BACKGROUND)
                    if (mode == ConfirmMode.ASK && gesture != PhoneAction.CoordinateGesture.TAP) {
                        val question = verdict as SafetyGate.Verdict.Confirm
                        assertTrue(question.request.allowRound)
                        assertFalse(question.request.firstInApp)
                        assertTrue(question.request.sentence.contains("This is where the most recent background screenshot is"))
                    } else assertSame(SafetyGate.Verdict.Allow, verdict)
                }
            }
            assertTrue(gate.checkWrite(WriteKind.TAP_XY, null, SafetyRules.DEFAULT_DENY.first(), "Blocked",
                coordinate = PhoneAction.TapXY("b1", 1, 1), screen = PhoneScreen.BACKGROUND) is SafetyGate.Verdict.Refuse)
            assertTrue(gate.checkWrite(WriteKind.TAP_XY, null, "com.android.settings", "Settings",
                coordinate = PhoneAction.TapXY("b1", 1, 1), screen = PhoneScreen.BACKGROUND) is SafetyGate.Verdict.Refuse)
        }
    }

}
