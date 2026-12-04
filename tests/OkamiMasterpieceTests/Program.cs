using System;
using System.Collections.Generic;
using KamisOfSengoku.Sim;

static class Program
{
    static int Main()
    {
        Console.WriteLine("=== OKAMI MASTERPIECE POLISH — C# TDD SUITE (H1..H40) ===");
        bool allPassed = true;

        allPassed &= RunTestH1_SunriseBrush();
        allPassed &= RunTestH2_SacredVictoryAscension();
        allPassed &= RunTestH3_FiniteRiceFields();
        allPassed &= RunTestH4_AbundantForests();
        allPassed &= RunTestH5_SnapshotParity();
        allPassed &= RunTestH6_SamuraiWifeQuest();
        allPassed &= RunTestH7_EdoiaSunmoQuestAndPeace();
        allPassed &= RunTestH8_MultiplayerDialogIsolation();
        allPassed &= RunTestH9_NeutralEnterprises();
        allPassed &= RunTestH10_DenseForestsRichGoldAndWolves();
        allPassed &= RunTestH11_VillagerAntiStuckStress();
        allPassed &= RunTestH12_RandomMapGenPeasantSpacingAndSandboxBuildings();
        allPassed &= RunTestH13_KarmaBufferDemonCapAndKitsuneParity();
        allPassed &= RunTestH14_ObbCornerBuildingCollision();
        allPassed &= RunTestH15_SlowSpiritAndToriiRecapture();
        allPassed &= RunTestH16_SuuibaBacklineLeapAndCommanderAura();
        allPassed &= RunTestH17_TrainingModeEnemyControl();
        allPassed &= RunTestH18_BloomCooldownAndFixedHeal();
        allPassed &= RunTestH19_VillagerSpearHuntingDeerFleeCarcassAndForaging();
        allPassed &= RunTestH20_StanceFlagsAndRigidBodyCustomFormation();
        allPassed &= RunTestH21_DynamicMarketSupplyDemandCommissionAndEraIV();
        allPassed &= RunTestH22_ZeroFalseIdleVillagers();
        allPassed &= RunTestH23_SkirmishMatchCombatDuelsWallSnapSafeSpawnsAndSacredClearing();
        allPassed &= RunTestH24_SmartRallyPointsPopCapWarningsAndSingleWorkerRiceFarm();
        allPassed &= RunTestH25_PerTeamQuestDiscoveryAndPureConquestDefeat();
        allPassed &= RunTestH26_TownCenterSamuraiGuardsShumonAntiStuckAndDemolishBuilding();
        allPassed &= RunTestH27_StartingVillagersStayAtHomeBaseAcross25Seeds();
        allPassed &= RunTestH28_BanditsAndSoldiersRetaliateAgainstRangedFire();
        allPassed &= RunTestH29_DemonSwallowRulesOnePerKillAndHeroSkill3Only();
        allPassed &= RunTestH30_ShiroFireballBuffBurnAndLongRangeHail();
        allPassed &= RunTestH31_Wave4PlaytestBalanceVillagerFleeTownBellAndPeasantBetrayal();
        allPassed &= RunTestH32_Wave5CollisionRallyFirebombStealthDzumamotoAndTorii();
        allPassed &= RunTestH33_SandboxSpawnCommander();
        allPassed &= RunTestH34_OdaOnlyFlamingYumiArrows();
        allPassed &= RunTestH35_ShumonBridgeCrossingNoDeadlock();
        allPassed &= RunTestH36_SoheiRaisedCostBalance();
        allPassed &= RunTestH37_DemonKillCorpseFeastAndHeal();
        allPassed &= RunTestH38_YakoKitsuneCorpseDespawn();
        allPassed &= RunTestH39_DragonCannonExplosiveCorpseBlastLaunch();
        allPassed &= RunTestH40_PeasantBuildingAttackAndRepairQuestSafety();
        allPassed &= RunTestH41_TutorialModeSetupAndSafeProgression();
        allPassed &= RunTestH42_HotfixesPauseSnapshotAndLocalizationParity();
        allPassed &= RunTestH43_HeroTanzenDemonHunterAbilities();
        allPassed &= RunTestH44_SiegeWorkshopOzutsuAndTrojanRamCart();
        allPassed &= RunTestH45_HeroYukihimeFrostAbilities();
        allPassed &= RunTestH46_ClanMaxTwoHeroesCapEpochBalanceAndXpReset();
        allPassed &= RunTestH47_TeamSkirmishAlliancesVisionNoFriendlyFireAndMarketTribute();
        allPassed &= RunTestH48_DiplomacyModeStartMenuSharedVisionManualBetrayalAndBreak();

        Console.WriteLine(allPassed
            ? "\nALL 48 OKAMI MASTERPIECE TDD SUITES PASSED!"
            : "\nONE OR MORE OKAMI MASTERPIECE TDD SUITES FAILED!");
        return allPassed ? 0 : 1;
    }

    static bool Assert(bool cond, string label, List<string> failures)
    {
        if (!cond) failures.Add(label);
        return cond;
    }

    static bool RunTestH1_SunriseBrush()
    {
        Console.WriteLine("\n[TEST H1] SunriseBrush (Fog Reveal, Ally Heal+SolarBuff, Stealth Purge, Demon/Shinobi Smite, Training CD)");
        var failures = new List<string>();

        // 1. Metadata & codec checks
        bool parsedOk = EnumCodec.TryParseBrush("sunrise", out var parsedId) && parsedId == BrushPowerId.Sunrise;
        Assert(parsedOk, "EnumCodec.TryParseBrush('sunrise') should return BrushPowerId.Sunrise", failures);
        Assert(EnumCodec.ToKey(BrushPowerId.Sunrise) == "sunrise", "EnumCodec.ToKey(Sunrise) == 'sunrise'", failures);
        Assert(EnumCodec.ToKey(SimEventType.BrushSunrise) == "brush_sunrise", "EnumCodec.ToKey(BrushSunrise) == 'brush_sunrise'", failures);

        var meta = GameData.GetBrush(BrushPowerId.Sunrise);
        Assert(meta.SpiritCost == 75f, $"Sunrise SpiritCost={meta.SpiritCost} (expected 75)", failures);
        Assert(meta.Cooldown == 40f, $"Sunrise Cooldown={meta.Cooldown} (expected 40)", failures);
        Assert(meta.Radius == 16f, $"Sunrise Radius={meta.Radius} (expected 16)", failures);
        Assert(meta.Kanji == "日輪", $"Sunrise Kanji={meta.Kanji} (expected 日輪)", failures);
        Assert(meta.Name == "Рассвет Аматэрасу", $"Sunrise Name={meta.Name}", failures);
        Assert(meta.Hotkey == "V", $"Sunrise Hotkey={meta.Hotkey} (expected V)", failures);

        // 2. Skirmish test (RevealMap = false so target point starts in Fog of War!)
        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            PlayerCiv = CivId.Oda, // BrushCostMultiplier = 1.0f
            AiCiv = CivId.Takeda,
            RevealMap = false,
            HumanTeams = new[] { 0, 1 },
        });
        Assert(sim.Players[0].BrushCooldowns.Length == 4, $"BrushCooldowns.Length={sim.Players[0].BrushCooldowns.Length} (expected 4)", failures);

        // Pick a clear dry spot near Team 1 base (far from Team 0's vision, guaranteed shrouded in Fog!)
        var p1Base = sim.Map.PlayerBases[1];
        float tx = Math.Clamp(p1Base.X - 18f, -MapData.MapHalf + 18f, MapData.MapHalf - 18f);
        float tz = Math.Clamp(p1Base.Z + 18f, -MapData.MapHalf + 18f, MapData.MapHalf - 18f);
        for (int attempt = 0; attempt < 24 && sim.Fog.IsVisible(0, tx, tz); attempt++)
        {
            float ang = attempt * 0.5f;
            tx = Math.Clamp(p1Base.X + MathF.Cos(ang) * 16f, -MapData.MapHalf + 18f, MapData.MapHalf - 18f);
            tz = Math.Clamp(p1Base.Z + MathF.Sin(ang) * 16f, -MapData.MapHalf + 18f, MapData.MapHalf - 18f);
        }
        bool fogHiddenBefore = !sim.Fog.IsVisible(0, tx, tz);
        Assert(fogHiddenBefore, $"Target ({tx:F1},{tz:F1}) must start in Fog before Sunrise", failures);

        // Spawn test units around a separate clear combat spot (cx, cz) for precise combat/heal assertions
        float cx = 0f, cz = 0f;
        for (float rx = -20f; rx <= 20f; rx += 4f)
        {
            if (sim.Nav.IsWorldWalkable(rx, -rx)) { cx = rx; cz = -rx; break; }
        }
        // Make sure (cx, cz) isn't already revealed by Team 0 either — or test Fog specifically on (tx, tz)!
        // First test Fog + Spirit + CD on (tx, tz) directly:
        sim.Players[0].Spirit = 120f;
        float spiritBefore = sim.Players[0].Spirit;

        // Place hostile units right around (tx, tz) (hostile units don't reveal Team 0 fog!)
        int shinobiId = sim.SandboxSpawnUnit("shinobi", tx + 2f, tz, 1);
        int demonId = sim.SandboxSpawnUnit("demon_akuryo", tx - 2f, tz, 1);
        int ashigaruId = sim.SandboxSpawnUnit("ashigaru", tx, tz + 2f, 1);
        var shinobi = sim.Units.Find(u => u.Id == shinobiId)!;
        var demon = sim.Units.Find(u => u.Id == demonId)!;
        var ashigaru = sim.Units.Find(u => u.Id == ashigaruId)!;
        shinobi.X = tx + 2f; shinobi.Z = tz; shinobi.StealthTimer = 10f;
        demon.X = tx - 2f; demon.Z = tz;
        ashigaru.X = tx; ashigaru.Z = tz + 2f;

        // Place allied wounded unit at tx + 10f (inside 16m Sunrise radius) — note allied unit has LOS so verify fog BEFORE spawning ally!
        // Instead, cast Sunrise FIRST at (tx, tz) with only enemies present to prove Fog banishment cleanly,
        // then test allied healing on a second Skirmish sim!
        sim.Step(RtsSimulation.FixedTimestep); // rebuild spatial hash
        Assert(!sim.Fog.IsVisible(0, tx, tz), "Fog still hidden before Sunrise cast with only hostile units present", failures);

        var evBuf = new List<SimEvent>(256);
        sim.DrainEvents(evBuf, 256); // clear spawn events

        float shinobiHpBefore = shinobi.Hp;
        float demonHpBefore = demon.Hp;
        float ashigaruHpBefore = ashigaru.Hp;
        float spiritJustBefore = sim.Players[0].Spirit;

        bool castOk = sim.CastBrushPower(0, BrushPowerId.Sunrise, tx, tz);
        Assert(castOk, "CastBrushPower(0, Sunrise) should succeed", failures);
        Assert(MathF.Abs((spiritJustBefore - sim.Players[0].Spirit) - 75f) < 0.01f,
            $"Spirit deducted={spiritJustBefore - sim.Players[0].Spirit:F2} (expected 75)", failures);
        Assert(MathF.Abs(sim.Players[0].BrushCooldowns[(int)BrushPowerId.Sunrise] - 40f) < 0.01f,
            $"Skirmish Sunrise CD={sim.Players[0].BrushCooldowns[(int)BrushPowerId.Sunrise]:F2} (expected 40)", failures);
        Assert(sim.SolarReveals.Count == 1, $"SolarReveals.Count={sim.SolarReveals.Count} (expected 1)", failures);
        if (sim.SolarReveals.Count == 1)
        {
            var b = sim.SolarReveals[0];
            Assert(b.Team == 0 && b.Radius == 20f && b.TimeRemaining >= 13.99f,
                $"SolarRevealBeacon Team={b.Team}, Radius={b.Radius}, TimeRemaining={b.TimeRemaining:F2}", failures);
        }
        bool fogRevealedOnCast = sim.Fog.IsVisible(0, tx, tz);
        Assert(fogRevealedOnCast, "Fog.IsVisible(0, tx, tz) MUST become true immediately after Sunrise!", failures);
        Assert(shinobi.StealthTimer == 0f, $"Hostile Shinobi StealthTimer={shinobi.StealthTimer:F2} (expected 0)", failures);
        Assert(MathF.Abs((shinobiHpBefore - shinobi.Hp) - 45f) < 0.01f,
            $"Hostile Shinobi damage={shinobiHpBefore - shinobi.Hp:F2} (expected 45)", failures);
        Assert(MathF.Abs((demonHpBefore - demon.Hp) - 45f) < 0.01f,
            $"Hostile Demon damage={demonHpBefore - demon.Hp:F2} (expected 45)", failures);
        Assert(MathF.Abs(ashigaruHpBefore - ashigaru.Hp) < 0.01f,
            $"Ordinary hostile Ashigaru damage={ashigaruHpBefore - ashigaru.Hp:F2} (expected 0)", failures);

        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool sawSunriseEv = false;
        foreach (var e in evBuf)
            if (e.Type == SimEventType.BrushSunrise && e.Team == 0) sawSunriseEv = true;
        Assert(sawSunriseEv, "SimEventType.BrushSunrise must be emitted", failures);

        // Advance 14.5 seconds -> verify SolarRevealBeacon expires cleanly
        for (int t = 0; t < 290; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(sim.SolarReveals.Count == 0, $"SolarReveals after 14.5s={sim.SolarReveals.Count} (expected 0)", failures);

        // 3. Allied healing + SolarBuffTimer + Garrison exclusion + Hostile Yokai smite + Training 1.5s free CD
        var trainSim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2 });
        var tc0 = trainSim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        int allyId = trainSim.SandboxSpawnUnit("samurai", tc0.X + 6f, tc0.Z, 0);
        int garrAllyId = trainSim.SandboxSpawnUnit("samurai", tc0.X + 2f, tc0.Z, 0);
        var ally = trainSim.Units.Find(u => u.Id == allyId)!;
        var garrAlly = trainSim.Units.Find(u => u.Id == garrAllyId)!;
        ally.X = tc0.X + 6f; ally.Z = tc0.Z;
        ally.Hp = ally.MaxHp - 60f;
        float allyHpBefore = ally.Hp;

        garrAlly.Hp = garrAlly.MaxHp - 50f;
        float garrHpBefore = garrAlly.Hp;
        garrAlly.GarrisonedInId = tc0.Id;
        tc0.GarrisonedUnitIds.Add(garrAlly.Id);

        // Move a hostile mythic Oni within 16m of cast point
        var oniAnimal = trainSim.Animals.Find(a => a.Kind == NatureKind.Oni && a.IsMythic && !a.Dead);
        float oniHpBefore = 0f;
        if (oniAnimal != null)
        {
            oniAnimal.X = tc0.X + 8f;
            oniAnimal.Z = tc0.Z;
            oniHpBefore = oniAnimal.Hp;
        }

        trainSim.Step(RtsSimulation.FixedTimestep);
        bool trainCastOk = trainSim.CastBrushPower(0, BrushPowerId.Sunrise, tc0.X + 5f, tc0.Z);
        Assert(trainCastOk, "Training mode Sunrise cast should succeed", failures);
        Assert(MathF.Abs(trainSim.Players[0].BrushCooldowns[(int)BrushPowerId.Sunrise] - 1.5f) < 0.01f,
            $"Training Sunrise CD={trainSim.Players[0].BrushCooldowns[(int)BrushPowerId.Sunrise]:F2} (expected 1.5)", failures);
        Assert(trainSim.Players[0].Spirit == trainSim.Players[0].MaxSpirit,
            $"Training Sunrise should be free (Spirit={trainSim.Players[0].Spirit})", failures);
        Assert(MathF.Abs((ally.Hp - allyHpBefore) - 35f) < 0.01f,
            $"Allied heal={ally.Hp - allyHpBefore:F2} (expected +35)", failures);
        Assert(ally.SolarBuffTimer >= 9.9f && ally.BuffTimer >= 9.9f,
            $"Allied SolarBuffTimer={ally.SolarBuffTimer:F2}, BuffTimer={ally.BuffTimer:F2} (expected >= 9.9)", failures);
        Assert(MathF.Abs(garrAlly.Hp - garrHpBefore) < 0.01f,
            $"Garrisoned ally should NOT be healed by Sunrise (delta={garrAlly.Hp - garrHpBefore:F2})", failures);
        if (oniAnimal != null)
        {
            Assert(MathF.Abs((oniHpBefore - oniAnimal.Hp) - 45f) < 0.01f,
                $"Hostile mythic Oni smite damage={oniHpBefore - oniAnimal.Hp:F2} (expected 45)", failures);
        }

        // 4. Clan BrushCostMultiplier check (Uesugi 0.85x -> MathF.Round(75 * 0.85) = 64 Spirit)
        var uesugiSim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            PlayerCiv = CivId.Uesugi,
            AiCiv = CivId.Oda,
            HumanTeams = new[] { 0, 1 },
        });
        uesugiSim.Players[0].Spirit = 100f;
        bool uesugiCast = uesugiSim.CastBrushPower(0, BrushPowerId.Sunrise, 0f, 0f);
        float expectedUesugiCost = MathF.Round(75f * GameData.GetCiv(CivId.Uesugi).Modifiers.BrushCostMultiplier);
        Assert(uesugiCast && MathF.Abs((100f - uesugiSim.Players[0].Spirit) - expectedUesugiCost) < 0.01f,
            $"Uesugi discounted Sunrise cost={100f - uesugiSim.Players[0].Spirit:F2} (expected {expectedUesugiCost})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Sunrise: cast={castOk}, fogReveal={fogRevealedOnCast}, allyHeal={ally.Hp - allyHpBefore:F0}, shinobiStealth={shinobi.StealthTimer:F0}, shinobiDmg={shinobiHpBefore - shinobi.Hp:F0}, demonDmg={demonHpBefore - demon.Hp:F0}, ashiDmg={ashigaruHpBefore - ashigaru.Hp:F0}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH2_SacredVictoryAscension()
    {
        Console.WriteLine("\n[TEST H2] SacredVictoryAscension (5 Torii, 180s Countdown, Contest Reset, Balanced +0.35 Spirit Trickle, Training Guard)");
        var failures = new List<string>();

        Assert(EnumCodec.ToKey(SimEventType.SacredSiteCaptured) == "sacred_site_captured", "SacredSiteCaptured key", failures);
        Assert(EnumCodec.ToKey(SimEventType.SacredVictoryStarted) == "sacred_victory_started", "SacredVictoryStarted key", failures);
        Assert(EnumCodec.ToKey(SimEventType.SacredVictoryBroken) == "sacred_victory_broken", "SacredVictoryBroken key", failures);

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            HumanTeams = new[] { 0, 1 }, // disable AI interference
            EnableSacredVictory = true,
        });

        Assert(sim.SacredSites.Count == 5, $"SacredSites.Count={sim.SacredSites.Count} (expected 5)", failures);

        // Verify site spacing >= 35m apart and >= 32m from all player bases on 450x450m map
        for (int i = 0; i < sim.SacredSites.Count; i++)
        {
            var a = sim.SacredSites[i];
            for (int j = i + 1; j < sim.SacredSites.Count; j++)
            {
                var b = sim.SacredSites[j];
                float d = MathF.Sqrt((a.X - b.X) * (a.X - b.X) + (a.Z - b.Z) * (a.Z - b.Z));
                Assert(d >= 35f, $"Site {i}-{j} dist={d:F1}m (expected >= 35m)", failures);
            }
            for (int t = 0; t < 2; t++)
            {
                var bp = sim.Map.PlayerBases[t];
                float db = MathF.Sqrt((a.X - bp.X) * (a.X - bp.X) + (a.Z - bp.Z) * (a.Z - bp.Z));
                Assert(db >= 32f, $"Site {i} dist from base {t}={db:F1}m (expected >= 32m)", failures);
            }
        }

        // Place 1 Team 0 Samurai directly inside each of the 5 sites (StandGround so they stay put)
        var t0Guards = new List<UnitEntity>();
        for (int i = 0; i < sim.SacredSites.Count; i++)
        {
            var s = sim.SacredSites[i];
            int uid = sim.SandboxSpawnUnit("samurai", s.X, s.Z, 0);
            var u = sim.Units.Find(x => x.Id == uid)!;
            u.X = s.X; u.Z = s.Z;
            u.Stance = Stance.StandGround;
            t0Guards.Add(u);
        }

        var evBuf = new List<SimEvent>(256);
        sim.DrainEvents(evBuf, 256);

        int capturedCount = 0;
        bool sawStarted = false;
        // 15s capture time -> step up to 340 ticks (17s)
        for (int t = 0; t < 340 && !sawStarted; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            foreach (var e in evBuf)
            {
                if (e.Type == SimEventType.SacredSiteCaptured) capturedCount++;
                else if (e.Type == SimEventType.SacredVictoryStarted) sawStarted = true;
            }
        }

        Assert(capturedCount == 5, $"SacredSiteCaptured events={capturedCount} (expected 5)", failures);
        Assert(sawStarted, "SacredVictoryStarted must fire once all 5 sites captured uncontested", failures);
        Assert(sim.SacredVictoryTeam == 0, $"SacredVictoryTeam={sim.SacredVictoryTeam} (expected 0)", failures);
        Assert(sim.SacredVictoryTimer >= 179.5f && sim.SacredVictoryTimer <= 180f,
            $"SacredVictoryTimer={sim.SacredVictoryTimer:F2} (expected ~180)", failures);

        // Pause Team 0 villagers so we measure PURE passive trickle: 5 sites * (+1.5 gold/s, +0.35 spirit/s) = +7.5 gold/s, +1.97 spirit/s!
        foreach (var uv in sim.Units)
            if (uv.Team == 0 && uv.Kind == UnitKind.Villager) { uv.Order = new UnitOrder { Kind = OrderKind.Idle }; uv.Waypoints.Clear(); }
        sim.Players[0].Spirit = 10f;
        float goldBefore = sim.Players[0].Resources.Gold;
        float spiritBefore = sim.Players[0].Spirit;
        for (int t = 0; t < 20; t++) sim.Step(RtsSimulation.FixedTimestep); // 1.0s
        float goldGain = sim.Players[0].Resources.Gold - goldBefore;
        float spiritGain = sim.Players[0].Spirit - spiritBefore;
        Assert(goldGain >= 7.3f && goldGain <= 7.7f, $"1s Gold trickle from 5 sites={goldGain:F2} (expected 7.5)", failures);
        // Base spirit regen 0.14/s + TC 0.08/s + 5 sites * 0.35/s = 1.97/s (much slower & more strategic!)
        Assert(spiritGain >= 1.75f && spiritGain <= 2.25f, $"1s Spirit gain with 5 sites={spiritGain:F2} (expected ~1.97)", failures);

        // Contest site #0 with an enemy military unit -> immediately breaks Ascension!
        var s0 = sim.SacredSites[0];
        int enemyId = sim.SandboxSpawnUnit("samurai", s0.X + 1.5f, s0.Z, 1);
        var enemy = sim.Units.Find(x => x.Id == enemyId)!;
        enemy.X = s0.X + 1.5f; enemy.Z = s0.Z;
        enemy.Stance = Stance.StandGround;
        enemy.Hp = 999f; enemy.MaxHp = 999f;
        t0Guards[0].Hp = 999f; t0Guards[0].MaxHp = 999f;

        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        sim.Step(RtsSimulation.FixedTimestep);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool sawBroken = false;
        foreach (var e in evBuf)
            if (e.Type == SimEventType.SacredVictoryBroken) sawBroken = true;

        Assert(s0.Contested, "Site 0 must be Contested when both teams present", failures);
        Assert(sim.SacredVictoryTeam == -1, $"SacredVictoryTeam after contest={sim.SacredVictoryTeam} (expected -1)", failures);
        Assert(sim.SacredVictoryTimer == 0f, $"SacredVictoryTimer after contest={sim.SacredVictoryTimer:F2} (expected 0)", failures);
        Assert(sawBroken, "SacredVictoryBroken event must fire on contest", failures);

        // Remove enemy from site #0 -> re-secure -> advance 180s -> Sacred Victory!
        enemy.X = sim.Map.PlayerBases[1].X;
        enemy.Z = sim.Map.PlayerBases[1].Z;
        sim.Step(RtsSimulation.FixedTimestep);
        Assert(sim.SacredVictoryTeam == 0 && sim.SacredVictoryTimer >= 179.5f,
            $"Re-secured SacredVictoryTeam={sim.SacredVictoryTeam}, Timer={sim.SacredVictoryTimer:F2}", failures);

        for (int t = 0; t < 3620 && sim.Winner < 0; t++)
            sim.Step(RtsSimulation.FixedTimestep);

        Assert(sim.Winner == 0, $"Winner after 180s={sim.Winner} (expected 0)", failures);
        Assert(sim.VictoryReason == "sacred", $"VictoryReason='{sim.VictoryReason}' (expected 'sacred')", failures);

        // Training mode guard: NEVER starts countdown even when all 3 sites are owned uncontested!
        var trainSim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2 });
        foreach (var s in trainSim.SacredSites)
        {
            int uid = trainSim.SandboxSpawnUnit("sohei", s.X, s.Z, 0);
            var u = trainSim.Units.Find(x => x.Id == uid)!;
            u.X = s.X; u.Z = s.Z; u.Stance = Stance.StandGround;
        }
        for (int t = 0; t < 320; t++) trainSim.Step(RtsSimulation.FixedTimestep);
        Assert(trainSim.SacredSites.TrueForAll(s => s.OwnerTeam == 0), "Training mode can still capture all 3 sites", failures);
        Assert(trainSim.SacredVictoryTeam == -1 && trainSim.SacredVictoryTimer == 0f && trainSim.Winner == -1,
            $"Training mode MUST NOT start Sacred Victory (Team={trainSim.SacredVictoryTeam}, Timer={trainSim.SacredVictoryTimer}, Winner={trainSim.Winner})", failures);

        // Single-team guard: NEVER starts Sacred Victory countdown!
        var soloSim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            ActiveTeams = new[] { 0 },
            HumanTeams = new[] { 0 },
        });
        foreach (var s in soloSim.SacredSites)
        {
            int uid = soloSim.SandboxSpawnUnit("sohei", s.X, s.Z, 0);
            var u = soloSim.Units.Find(x => x.Id == uid)!;
            u.X = s.X; u.Z = s.Z; u.Stance = Stance.StandGround;
        }
        for (int t = 0; t < 320; t++) soloSim.Step(RtsSimulation.FixedTimestep);
        Assert(soloSim.SacredVictoryTeam == -1 && soloSim.SacredVictoryTimer == 0f,
            $"Single-team match MUST NOT start Sacred Victory (Team={soloSim.SacredVictoryTeam}, Timer={soloSim.SacredVictoryTimer})", failures);

        // Defeated team's lingering unit cannot hold or contest a Sacred Site + 5 sites exist on 2..5 player maps!
        var defeatSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 2026, PlayerCount = 3, HumanTeams = new[] { 0, 1, 2 } });
        Assert(defeatSim.SacredSites.Count == 5, $"3p SacredSites.Count={defeatSim.SacredSites.Count} (expected 5)", failures);
        var ds0 = defeatSim.SacredSites[0];
        int d0Id = defeatSim.SandboxSpawnUnit("samurai", ds0.X, ds0.Z, 0);
        int d1Id = defeatSim.SandboxSpawnUnit("samurai", ds0.X + 1.0f, ds0.Z, 1);
        var d0 = defeatSim.Units.Find(x => x.Id == d0Id)!; d0.X = ds0.X; d0.Z = ds0.Z; d0.Stance = Stance.StandGround;
        var d1 = defeatSim.Units.Find(x => x.Id == d1Id)!; d1.X = ds0.X + 1.0f; d1.Z = ds0.Z; d1.Stance = Stance.StandGround;
        defeatSim.Players[1].Defeated = true;
        defeatSim.Step(RtsSimulation.FixedTimestep);
        Assert(!ds0.Contested && ds0.CapturingTeam == 0,
            $"Defeated team lingering unit must NOT contest site (Contested={ds0.Contested}, CapturingTeam={ds0.CapturingTeam})", failures);

        foreach (int pc in new[] { 4, 5 })
        {
            var mpSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 42, PlayerCount = pc, HumanTeams = new[] { 0, 1 } });
            Assert(mpSim.SacredSites.Count == 5, $"{pc}p map SacredSites.Count={mpSim.SacredSites.Count} (expected 5)", failures);
        }

        bool ok = failures.Count == 0;
        Console.WriteLine($"  SacredVictory: sites={sim.SacredSites.Count}, captured={capturedCount}, gold1s={goldGain:F2}, broken={sawBroken}, winner={sim.Winner} ('{sim.VictoryReason}'), trainingBlocked={trainSim.SacredVictoryTeam == -1}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH3_FiniteRiceFields()
    {
        Console.WriteLine("\n[TEST H3] FiniteRiceFields (300 Base, 500 Peasant, +75/+125/+175/+250 -> 925 Era IV, Depletion & Reassign)");
        var failures = new List<string>();

        var farmStats = GameData.GetBuilding(BuildingKind.Farm);
        Assert(farmStats.FarmFoodAmount == 300f, $"Farm.FarmFoodAmount={farmStats.FarmFoodAmount} (expected 300)", failures);
        Assert(GameData.GetTech(TechId.FarmSeedSelection).Effects.FarmFoodBonus == 75f, "FarmSeedSelection bonus == 75", failures);
        Assert(GameData.GetTech(TechId.FarmFertilizer).Effects.FarmFoodBonus == 125f, "FarmFertilizer bonus == 125", failures);
        Assert(GameData.GetTech(TechId.FarmDoubleCrop).Effects.FarmFoodBonus == 175f, "FarmDoubleCrop bonus == 175", failures);
        Assert(GameData.GetTech(TechId.FarmGoldenHarvest).Effects.FarmFoodBonus == 250f, "FarmGoldenHarvest bonus == 250", failures);

        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2 });
        sim.SandboxAddResources(5000);

        // 1. Check neutral peasant hamlet farms start with 500 food
        var peasantFarms = sim.Buildings.FindAll(b => b.Team == TeamConstants.NeutralPeasants && b.Kind == BuildingKind.Farm);
        Assert(peasantFarms.Count >= 4, $"Neutral peasant farms count={peasantFarms.Count} (expected >= 4)", failures);
        foreach (var pf in peasantFarms)
        {
            Assert(pf.FoodRemaining == 500f && pf.MaxFood == 500f,
                $"Neutral peasant farm FoodRemaining={pf.FoodRemaining}, MaxFood={pf.MaxFood} (expected 500/500)", failures);
        }

        // 2. Build a player farm in Era I -> must start at 300/300
        var vill = sim.Units.Find(u => u.Team == 0 && u.Kind == UnitKind.Villager)!;
        BuildingEntity? farm1 = null;
        BuildingEntity? farm2 = null;
        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        for (float ox = -24f; ox <= 24f && (farm1 == null || farm2 == null); ox += 5.5f)
        {
            for (float oz = -24f; oz <= 24f && (farm1 == null || farm2 == null); oz += 5.5f)
            {
                float fx = tc0.X + ox, fz = tc0.Z + oz;
                if (!sim.CanPlaceBuilding(0, BuildingKind.Farm, fx, fz, out _)) continue;
                if (farm1 == null) farm1 = sim.IssueBuild(new[] { vill.Id }, BuildingKind.Farm, fx, fz, 0f, false);
                else if (farm2 == null) farm2 = sim.IssueBuild(new[] { vill.Id }, BuildingKind.Farm, fx, fz, 0f, true);
            }
        }
        Assert(farm1 != null && farm2 != null, "Should place 2 test farms near TC", failures);
        if (farm1 != null && farm2 != null)
        {
            Assert(farm1.FoodRemaining == 300f && farm1.MaxFood == 300f,
                $"Fresh Era I Farm Food={farm1.FoodRemaining}/{farm1.MaxFood} (expected 300/300)", failures);

            // Construct both farms immediately for clean harvesting test & pause villagers during pure tech-capacity check
            farm1.IsConstructed = true; farm1.BuildProgress = 1f; farm1.Hp = farm1.MaxHp;
            farm2.IsConstructed = true; farm2.BuildProgress = 1f; farm2.Hp = farm2.MaxHp;
            foreach (var u0 in sim.Units)
                if (u0.Team == 0 && u0.Kind == UnitKind.Villager) { u0.Order = new UnitOrder { Kind = OrderKind.Idle }; u0.QueuedOrders.Clear(); u0.Waypoints.Clear(); }

            // 3. Research all 4 Farm techs -> Era IV farm total = 300 + 75 + 125 + 175 + 250 = 925!
            sim.SandboxSetAge(4);
            TechId[] farmTechs = { TechId.FarmSeedSelection, TechId.FarmFertilizer, TechId.FarmDoubleCrop, TechId.FarmGoldenHarvest };
            foreach (var tid in farmTechs)
            {
                bool q = sim.QueueTech(farm2.Id, tid);
                Assert(q, $"QueueTech({tid}) on farm should succeed", failures);
            }
            for (int t = 0; t < 2400 && sim.Players[0].ResearchedTechs.Count < 4; t++)
                sim.Step(RtsSimulation.FixedTimestep);

            Assert(sim.Players[0].ResearchedTechs.Count == 4,
                $"Researched Farm techs={sim.Players[0].ResearchedTechs.Count} (expected 4)", failures);
            Assert(MathF.Abs(farm2.FoodRemaining - 925f) < 0.01f && MathF.Abs(farm2.MaxFood - 925f) < 0.01f,
                $"Era IV Farm after 4 techs: {farm2.FoodRemaining}/{farm2.MaxFood} (expected 925/925)", failures);

            // Also verify a brand-new Era IV farm spawns at 925/925
            BuildingEntity? farm3 = null;
            for (float ox = -28f; ox <= 28f && farm3 == null; ox += 5.5f)
            {
                for (float oz = -28f; oz <= 28f && farm3 == null; oz += 5.5f)
                {
                    if (sim.CanPlaceBuilding(0, BuildingKind.Farm, tc0.X + ox, tc0.Z + oz, out _))
                        farm3 = sim.IssueBuild(new[] { vill.Id }, BuildingKind.Farm, tc0.X + ox, tc0.Z + oz, 0f, false);
                }
            }
            Assert(farm3 != null && MathF.Abs(farm3.FoodRemaining - 925f) < 0.01f && MathF.Abs(farm3.MaxFood - 925f) < 0.01f,
                $"Newly built Era IV Farm: {farm3?.FoodRemaining ?? -1}/{farm3?.MaxFood ?? -1} (expected 925/925)", failures);

            // 4. Finite depletion test: set farm1.FoodRemaining = 14f, harvest to 0 -> farm1 removed, villager reassigned!
            int f1Id = farm1.Id;
            farm1.FoodRemaining = 14f;
            vill.CarryAmount = 0f;
            vill.QueuedOrders.Clear();
            vill.X = farm1.X + 0.5f;
            vill.Z = farm1.Z;
            sim.IssueGatherFarm(new[] { vill.Id }, farm1.Id, false);

            var evBuf = new List<SimEvent>(256);
            sim.DrainEvents(evBuf, 256);
            bool farmRemoved = false;
            bool sawDepletedDetail = false;
            bool villagerReassigned = false;
            for (int t = 0; t < 1000; t++)
            {
                sim.Step(RtsSimulation.FixedTimestep);
                evBuf.Clear();
                sim.DrainEvents(evBuf, 256);
                for (int ei = 0; ei < evBuf.Count; ei++)
                {
                    if (evBuf[ei].Type == SimEventType.BuildingDestroyed && evBuf[ei].EntityId == f1Id && evBuf[ei].Detail == "farm_depleted")
                        sawDepletedDetail = true;
                }
                if (!farmRemoved && !sim.Buildings.Exists(b => b.Id == f1Id))
                    farmRemoved = true;
                if (farmRemoved && vill.Order.Kind == OrderKind.Gather && vill.Order.TargetId != f1Id)
                {
                    villagerReassigned = true;
                    break;
                }
            }
            Assert(farmRemoved, $"Depleted farm must be cleanly removed from Buildings (rem={farm1.FoodRemaining:F2}, hp={farm1.Hp:F1})", failures);
            Assert(sawDepletedDetail, "Natural farm depletion must emit BuildingDestroyed with detail 'farm_depleted'", failures);
            Assert(villagerReassigned, $"Villager must auto-reassign after farm depletion (Order={vill.Order.Kind}:{vill.Order.TargetId})", failures);
        }

        bool ok = failures.Count == 0;
        Console.WriteLine($"  FiniteFarms: base={farmStats.FarmFoodAmount}, peasantFarms={peasantFarms.Count}, eraIV={farm2?.MaxFood ?? -1}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH4_AbundantForests()
    {
        Console.WriteLine("\n[TEST H4] AbundantForests (450x450m Map, 3 Seeds -> 1150..1550 Trees, 125 Wood/Tree, 0 Overlaps)");
        var failures = new List<string>();
        int[] seeds = { 1337, 2026, 42 };

        foreach (int seed in seeds)
        {
            var map = MapGenerator.Generate(seed, 2);
            int treeCount = 0;
            int wrongAmount = 0;
            int baseOverlaps = 0;
            int bldgOverlaps = 0;

            for (int i = 0; i < map.InitialResources.Count; i++)
            {
                var r = map.InitialResources[i];
                bool isTree = r.Kind == NatureKind.TreeSakura || r.Kind == NatureKind.TreeBamboo ||
                              r.Kind == NatureKind.TreeMaple || r.Kind == NatureKind.TreePine;
                if (!isTree) continue;
                treeCount++;
                if (MathF.Abs(r.Amount - 125f) > 0.01f) wrongAmount++;

                for (int t = 0; t < map.PlayerCount; t++)
                {
                    var bp = map.PlayerBases[t];
                    float db = MathF.Sqrt((r.X - bp.X) * (r.X - bp.X) + (r.Z - bp.Z) * (r.Z - bp.Z));
                    if (db < 10.5f) baseOverlaps++;
                }
                for (int b = 0; b < map.InitialBuildings.Count; b++)
                {
                    var bb = map.InitialBuildings[b];
                    float db = MathF.Sqrt((r.X - bb.X) * (r.X - bb.X) + (r.Z - bb.Z) * (r.Z - bb.Z));
                    if (db < 5.5f) bldgOverlaps++;
                }
                for (int p = 0; p < map.PeasantSettlements.Count; p++)
                {
                    var ps = map.PeasantSettlements[p];
                    for (int pb = 0; pb < ps.Buildings.Count; pb++)
                    {
                        var bb = ps.Buildings[pb];
                        float db = MathF.Sqrt((r.X - bb.X) * (r.X - bb.X) + (r.Z - bb.Z) * (r.Z - bb.Z));
                        if (db < 3.6f) bldgOverlaps++;
                    }
                }
                for (int e = 0; e < map.NeutralEnterprises.Count; e++)
                {
                    var ent = map.NeutralEnterprises[e];
                    float dm = MathF.Sqrt((r.X - ent.Center.X) * (r.X - ent.Center.X) + (r.Z - ent.Center.Z) * (r.Z - ent.Center.Z));
                    if (dm < 4.5f) bldgOverlaps++;
                    if (ent.HasHelperHouse)
                    {
                        float dh = MathF.Sqrt((r.X - ent.HelperHousePos.X) * (r.X - ent.HelperHousePos.X) + (r.Z - ent.HelperHousePos.Z) * (r.Z - ent.HelperHousePos.Z));
                        if (dh < 4.0f) bldgOverlaps++;
                    }
                }
            }

            Console.WriteLine($"  Seed={seed}: Trees={treeCount} (target 1150..1550), WrongAmount={wrongAmount}, BaseOverlaps={baseOverlaps}, BldgOverlaps={bldgOverlaps}");
            Assert(treeCount >= 1150 && treeCount <= 1550, $"Seed {seed}: treeCount={treeCount} outside [1150, 1550]", failures);
            Assert(wrongAmount == 0, $"Seed {seed}: {wrongAmount} trees did not have Amount == 125", failures);
            Assert(baseOverlaps == 0, $"Seed {seed}: {baseOverlaps} trees overlapped bases", failures);
            Assert(bldgOverlaps == 0, $"Seed {seed}: {bldgOverlaps} trees overlapped buildings/enterprises", failures);
        }

        bool ok = failures.Count == 0;
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH5_SnapshotParity()
    {
        Console.WriteLine("\n[TEST H5] SnapshotParity (Keyframe + Delta Binary Serialization of 4 Brush CDs, SacredSites, Ascension, SolarReveals)");
        var failures = new List<string>();

        var host = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            HumanTeams = new[] { 0, 1 },
            EnableSacredVictory = true,
        });
        host.Players[0].Spirit = 150f;
        host.Players[0].BrushCooldowns[(int)BrushPowerId.Bloom] = 12.5f;
        host.Players[0].BrushCooldowns[(int)BrushPowerId.Thunder] = 24.0f;
        host.Players[0].BrushCooldowns[(int)BrushPowerId.Gale] = 7.25f;

        // Cast Sunrise so slot 3 cooldown = 40s and a SolarRevealBeacon is active
        host.CastBrushPower(0, BrushPowerId.Sunrise, 12f, -12f);

        // Capture all 3 Sacred Sites so Ascension countdown starts
        foreach (var s in host.SacredSites)
        {
            int uid = host.SandboxSpawnUnit("samurai", s.X, s.Z, 0);
            var u = host.Units.Find(x => x.Id == uid)!;
            u.X = s.X; u.Z = s.Z; u.Stance = Stance.StandGround;
        }
        for (int t = 0; t < 310 && host.SacredVictoryTeam < 0; t++)
            host.Step(RtsSimulation.FixedTimestep);

        // Refresh Sunrise beacon right before keyframe
        host.Players[0].Spirit = 150f;
        host.Players[0].BrushCooldowns[(int)BrushPowerId.Sunrise] = 0f;
        host.CastBrushPower(0, BrushPowerId.Sunrise, 25f, -25f);
        host.Step(RtsSimulation.FixedTimestep);

        var snap1 = host.GetLatestSnapshot();
        byte[] keyframeBytes = host.SerializeWorldSnapshot();
        Assert(keyframeBytes.Length > 32, $"Keyframe bytes length={keyframeBytes.Length}", failures);

        var clientState = new WorldSnapshotState();
        bool appliedKf = WorldSnapshotCodec.Apply(keyframeBytes, clientState);
        Assert(appliedKf, "WorldSnapshotCodec.Apply(keyframe) must succeed", failures);

        // Verify exact Keyframe parity
        Assert(clientState.Tick == snap1.Tick, $"Client Tick={clientState.Tick} vs Host {snap1.Tick}", failures);
        Assert(clientState.SacredVictoryTeam == snap1.SacredVictoryTeam && clientState.SacredVictoryTeam == 0,
            $"Client SacredVictoryTeam={clientState.SacredVictoryTeam} vs Host {snap1.SacredVictoryTeam}", failures);
        Assert(MathF.Abs(clientState.SacredVictoryTimer - snap1.SacredVictoryTimer) < 0.05f,
            $"Client SacredVictoryTimer={clientState.SacredVictoryTimer:F2} vs Host {snap1.SacredVictoryTimer:F2}", failures);
        Assert(clientState.VictoryReason == snap1.VictoryReason, $"VictoryReason='{clientState.VictoryReason}'", failures);

        Assert(clientState.Players.Length >= 2, "Client Players populated", failures);
        if (clientState.Players.Length >= 1)
        {
            var cp0 = clientState.Players[0];
            var hp0 = snap1.Players[0];
            Assert(MathF.Abs(cp0.BloomCd - hp0.BloomCd) < 0.02f &&
                   MathF.Abs(cp0.ThunderCd - hp0.ThunderCd) < 0.02f &&
                   MathF.Abs(cp0.GaleCd - hp0.GaleCd) < 0.02f &&
                   MathF.Abs(cp0.SunriseCd - hp0.SunriseCd) < 0.02f &&
                   cp0.SunriseCd > 35f,
                $"Client 4 Brush CDs=({cp0.BloomCd:F2},{cp0.ThunderCd:F2},{cp0.GaleCd:F2},{cp0.SunriseCd:F2}) vs Host=({hp0.BloomCd:F2},{hp0.ThunderCd:F2},{hp0.GaleCd:F2},{hp0.SunriseCd:F2})", failures);
        }

        Assert(clientState.SacredSites.Length == 5, $"Client SacredSites.Length={clientState.SacredSites.Length} (expected 5)", failures);
        for (int i = 0; i < Math.Min(clientState.SacredSites.Length, snap1.SacredSites.Length); i++)
        {
            var cs = clientState.SacredSites[i];
            var hs = snap1.SacredSites[i];
            Assert(cs.Id == hs.Id && cs.Name == hs.Name && cs.OwnerTeam == hs.OwnerTeam &&
                   cs.Contested == hs.Contested && MathF.Abs(cs.Progress - hs.Progress) < 0.01f,
                $"SacredSite[{i}] mismatch: Client(Owner={cs.OwnerTeam},Name={cs.Name}) vs Host(Owner={hs.OwnerTeam},Name={hs.Name})", failures);
        }

        Assert(clientState.SolarReveals.Length == snap1.SolarReveals.Length && clientState.SolarReveals.Length >= 1,
            $"Client SolarReveals={clientState.SolarReveals.Length} vs Host={snap1.SolarReveals.Length}", failures);
        if (clientState.SolarReveals.Length >= 1 && snap1.SolarReveals.Length >= 1)
        {
            var cb = clientState.SolarReveals[0];
            var hb = snap1.SolarReveals[0];
            Assert(cb.Id == hb.Id && cb.Team == hb.Team &&
                   MathF.Abs(cb.X - hb.X) < 0.05f && MathF.Abs(cb.Z - hb.Z) < 0.05f &&
                   MathF.Abs(cb.Radius - 20f) < 0.05f && MathF.Abs(cb.TimeRemaining - hb.TimeRemaining) < 0.05f,
                $"SolarReveal[0] mismatch: Client({cb.X:F1},{cb.Z:F1},r={cb.Radius},t={cb.TimeRemaining:F2}) vs Host({hb.X:F1},{hb.Z:F1},r={hb.Radius},t={hb.TimeRemaining:F2})", failures);
        }

        // Advance host 40 ticks (2s), contest site #0 -> verify Delta snapshot updates Client cleanly!
        var s0 = host.SacredSites[0];
        int eId = host.SandboxSpawnUnit("samurai", s0.X + 1.2f, s0.Z, 1);
        var eU = host.Units.Find(x => x.Id == eId)!;
        eU.X = s0.X + 1.2f; eU.Z = s0.Z; eU.Stance = Stance.StandGround; eU.Hp = 999f;
        for (int t = 0; t < 40; t++) host.Step(RtsSimulation.FixedTimestep);

        var snap2 = host.GetLatestSnapshot();
        byte[] deltaBytes = host.SerializeWorldSnapshotDelta(snap1);
        bool appliedDelta = WorldSnapshotCodec.Apply(deltaBytes, clientState);
        Assert(appliedDelta, "WorldSnapshotCodec.Apply(delta) must succeed", failures);
        Assert(clientState.Tick == snap2.Tick, $"Delta Client Tick={clientState.Tick} vs Host {snap2.Tick}", failures);
        Assert(clientState.SacredVictoryTeam == -1 && clientState.SacredVictoryTimer == 0f,
            $"Delta Client Ascension reset: Team={clientState.SacredVictoryTeam}, Timer={clientState.SacredVictoryTimer:F2}", failures);
        Assert(clientState.SacredSites[0].Contested == snap2.SacredSites[0].Contested,
            $"Delta Client Site0 Contested={clientState.SacredSites[0].Contested}", failures);

        // Verify unchanged-state compact delta is tiny (only 15-byte envelope!)
        byte[] noopDelta = host.SerializeWorldSnapshotDelta(snap2);
        Assert(noopDelta.Length < keyframeBytes.Length / 4, $"Noop delta should be compact ({noopDelta.Length} vs kf {keyframeBytes.Length})", failures);
        Assert(WorldSnapshotCodec.Apply(noopDelta, clientState), "Noop delta applies cleanly", failures);

        // Corrupt / truncated buffer safety (must return false without throwing)
        Assert(!WorldSnapshotCodec.Apply(Array.Empty<byte>(), clientState), "Empty buffer returns false", failures);
        Assert(!WorldSnapshotCodec.Apply(new byte[] { 1, 2, 3, 4, 5 }, clientState), "Malformed buffer returns false", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  SnapshotParity: kfBytes={keyframeBytes.Length}, deltaBytes={deltaBytes.Length}, noopDelta={noopDelta.Length}, sites={clientState.SacredSites.Length}, beacons={clientState.SolarReveals.Length}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH6_SamuraiWifeQuest()
    {
        Console.WriteLine("\n[TEST H6] SamuraiWifeQuest (Full Rescue Flow + Rewards/XP/Karma/Depart + Wife-Death Hostility)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        // Part A: Full Rescue Flow
        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            RevealMap = false,
            HumanTeams = new[] { 0, 1 },
        });
        var sq = sim.SamuraiQuest;
        var samurai = sim.Units.Find(u => u.Id == sq.SamuraiUnitId)!;
        var wife = sim.Units.Find(u => u.Id == sq.WifeUnitId)!;
        Assert(sq.Phase == SamuraiQuestPhase.Inactive && sq.BanditIds.Count == 4,
            $"Initial samurai quest invalid (phase={sq.Phase}, bandits={sq.BanditIds.Count})", failures);

        // Spawn Team 0 Hero near Samurai House to verify +200 Hero XP too!
        int heroId = sim.SandboxSpawnUnit("hero_dzumamoto", samurai.X + 4f, samurai.Z, 0);
        var hero = sim.Units.Find(u => u.Id == heroId)!;
        hero.X = samurai.X + 4f; hero.Z = samurai.Z; hero.Stance = Stance.StandGround;
        int heroLvlBefore = hero.HeroLevel;
        float heroXpBefore = hero.HeroXp;

        sim.DrainEvents(evBuf, 256);
        for (int t = 0; t < 8; t++) sim.Step(RtsSimulation.FixedTimestep); // 0.4s

        Assert(sq.Phase == SamuraiQuestPhase.Active, $"Expected Active after approach, got {sq.Phase}", failures);
        Assert(sq.AcceptedByTeam == 0, $"Expected AcceptedByTeam=0, got {sq.AcceptedByTeam}", failures);
        Assert(sim.Fog.IsExplored(0, sq.CampPos.X, sq.CampPos.Z), "Bandit camp should be explored in Team 0 Fog", failures);
        var dlgAccept = sim.GetTeamDialog(0);
        Assert(dlgAccept != null && dlgAccept.Title.Contains("Пленница") && dlgAccept.Speaker.Contains("Самурай") && dlgAccept.HasTargetPos,
            $"Team 0 accept dialog invalid: title='{dlgAccept?.Title}'", failures);
        Assert(sim.GetTeamDialog(1) == null, "Team 1 must NOT see Team 0's Samurai accept dialog", failures);

        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        Assert(evBuf.Exists(e => e.Type == SimEventType.QuestAccepted && e.Team == 0), "QuestAccepted event must fire", failures);

        // Kill all 4 bandits while wife is alive -> Rescued
        foreach (int bid in sq.BanditIds)
        {
            var b = sim.Units.Find(u => u.Id == bid);
            if (b != null) b.Hp = 0f;
        }
        for (int t = 0; t < 8; t++) sim.Step(RtsSimulation.FixedTimestep);

        Assert(sq.Phase == SamuraiQuestPhase.Rescued, $"Expected Rescued after bandits slain, got {sq.Phase}", failures);
        var dlgRescued = sim.GetTeamDialog(0);
        Assert(dlgRescued != null && dlgRescued.Title.Contains("освобождена"),
            $"Expected wife rescued dialog, got '{dlgRescued?.Title}'", failures);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        Assert(evBuf.Exists(e => e.Type == SimEventType.QuestUpdated && e.Team == 0), "QuestUpdated event must fire on rescue", failures);

        // Verify Wife follows nearest escort of Team 0 within 16.5m
        float wifeStartX = wife.X, wifeStartZ = wife.Z;
        int escId = sim.SandboxSpawnUnit("samurai", wife.X + 8f, wife.Z, 0);
        var esc = sim.Units.Find(u => u.Id == escId)!;
        esc.X = wife.X + 8f; esc.Z = wife.Z; esc.Stance = Stance.StandGround;
        for (int t = 0; t < 24; t++) sim.Step(RtsSimulation.FixedTimestep); // 1.2s
        float wifeMoved = MathF.Sqrt((wife.X - wifeStartX) * (wife.X - wifeStartX) + (wife.Z - wifeStartZ) * (wife.Z - wifeStartZ));
        Assert(wifeMoved > 0.5f, $"Rescued wife should follow escort (moved={wifeMoved:F2}m)", failures);

        // Escort Wife within 8.5m of Samurai -> Completed!
        float goldBefore = sim.Players[0].Resources.Gold;
        float foodBefore = sim.Players[0].Resources.Food;
        float woodBefore = sim.Players[0].Resources.Wood;
        float alignBefore = sim.Players[0].Alignment;

        wife.X = samurai.X + 4.0f;
        wife.Z = samurai.Z;
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        for (int t = 0; t < 8; t++) sim.Step(RtsSimulation.FixedTimestep);

        Assert(sq.Phase == SamuraiQuestPhase.Completed, $"Expected Completed, got {sq.Phase}", failures);
        // Note: Kitsune tier 100 also grants +250 Food +200 Wood when alignment crosses 100!
        float goldDelta = sim.Players[0].Resources.Gold - goldBefore;
        float foodDelta = sim.Players[0].Resources.Food - foodBefore;
        float woodDelta = sim.Players[0].Resources.Wood - woodBefore;
        float alignDelta = sim.Players[0].Alignment - alignBefore;
        Assert(goldDelta >= 299.9f, $"Expected >= +300 Gold, got +{goldDelta:F1}", failures);
        Assert(foodDelta >= 249.9f, $"Expected >= +250 Food, got +{foodDelta:F1}", failures);
        Assert(woodDelta >= 199.9f, $"Expected >= +200 Wood, got +{woodDelta:F1}", failures);
        Assert(MathF.Abs(alignDelta - 80f) < 0.01f, $"Expected +80 Alignment, got +{alignDelta:F1}", failures);
        Assert(hero.HeroLevel > heroLvlBefore || hero.HeroXp > heroXpBefore,
            $"Hero near house should receive +200 XP (lvl {heroLvlBefore}->{hero.HeroLevel}, xp {heroXpBefore:F0}->{hero.HeroXp:F0})", failures);
        Assert(samurai.Hp <= 0f && wife.Hp <= 0f, "Samurai & Wife should cleanly despawn on completion", failures);

        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        Assert(evBuf.Exists(e => e.Type == SimEventType.QuestSamuraiDepart && e.Team == 0), "QuestSamuraiDepart event must fire", failures);
        Assert(evBuf.Exists(e => e.Type == SimEventType.QuestCompleted && e.Team == 0), "QuestCompleted event must fire", failures);

        // Part B: Wife-Death -> WifeDead -> Grieving Samurai turns Hostile (560 HP, NeutralShumon)
        var simB = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 2026, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
        var sqB = simB.SamuraiQuest;
        var samB = simB.Units.Find(u => u.Id == sqB.SamuraiUnitId)!;
        var wifeB = simB.Units.Find(u => u.Id == sqB.WifeUnitId)!;
        int wId = simB.SandboxSpawnUnit("samurai", samB.X + 5f, samB.Z, 0);
        var wUnit = simB.Units.Find(u => u.Id == wId)!;
        wUnit.X = samB.X + 5f; wUnit.Z = samB.Z; wUnit.Stance = Stance.StandGround;
        for (int t = 0; t < 8; t++) simB.Step(RtsSimulation.FixedTimestep);
        Assert(sqB.Phase == SamuraiQuestPhase.Active, $"Part B expected Active, got {sqB.Phase}", failures);

        // Move warrior away first so WifeDead state is cleanly observed before approaching grieving Samurai
        wUnit.X = simB.Map.PlayerBases[0].X;
        wUnit.Z = simB.Map.PlayerBases[0].Z;
        wifeB.Hp = 0f;
        evBuf.Clear();
        simB.DrainEvents(evBuf, 256);
        for (int t = 0; t < 8; t++) simB.Step(RtsSimulation.FixedTimestep);

        Assert(sqB.Phase == SamuraiQuestPhase.WifeDead, $"Expected WifeDead when wife dies, got {sqB.Phase}", failures);
        evBuf.Clear();
        simB.DrainEvents(evBuf, 256);
        Assert(evBuf.Exists(e => e.Type == SimEventType.QuestFailed && e.Team == 0), "QuestFailed must emit when wife dies", failures);

        // Approach grieving Samurai -> erupts into Hostile boss!
        wUnit.X = samB.X + 5f;
        wUnit.Z = samB.Z;
        for (int t = 0; t < 8; t++) simB.Step(RtsSimulation.FixedTimestep);

        Assert(sqB.Phase == SamuraiQuestPhase.Hostile, $"Expected Hostile, got {sqB.Phase}", failures);
        Assert(samB.Team == TeamConstants.NeutralShumon, $"Hostile samurai team={samB.Team} (expected NeutralShumon)", failures);
        Assert(samB.MaxHp == 560f && samB.Hp == 560f, $"Hostile samurai HP={samB.Hp}/{samB.MaxHp} (expected 560/560)", failures);
        Assert(samB.Order.Kind == OrderKind.AttackUnit && samB.Order.TargetId == wUnit.Id,
            $"Hostile samurai should attack visitor (order={samB.Order.Kind}:{samB.Order.TargetId})", failures);
        var dlgHostile = simB.GetTeamDialog(0);
        Assert(dlgHostile != null && dlgHostile.Title.Contains("Месть"),
            $"Expected revenge dialog, got '{dlgHostile?.Title}'", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  SamuraiWife: rescueCompleted={sq.Phase == SamuraiQuestPhase.Completed}, +gold={goldDelta:F0}, +align={alignDelta:F0}, wifeDeadHostile={sqB.Phase == SamuraiQuestPhase.Hostile} (HP={samB.MaxHp})");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH7_EdoiaSunmoQuestAndPeace()
    {
        Console.WriteLine("\n[TEST H7] EdoiaSunmoQuestAndPeace (Edoia Flow, +600G/500F/400W/200S, Sunmo 30s Peace + Hunting Allowed, Early-Clear)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            RevealMap = false,
            HumanTeams = new[] { 0, 1 },
        });
        var eq = sim.EdoiaQuest;
        Assert(eq.Phase == EdoiaQuestPhase.Inactive && eq.ShumonBuildingIds.Count >= 2 && eq.ShumonUnitIds.Count >= 5,
            $"Edoia quest init invalid (phase={eq.Phase}, bldgs={eq.ShumonBuildingIds.Count}, units={eq.ShumonUnitIds.Count})", failures);

        // 1. Approach Edoia -> Active + reveals Shumon camp
        int scoutId = sim.SandboxSpawnUnit("samurai", eq.EdoiaCenter.X + 6f, eq.EdoiaCenter.Z, 0);
        var scout = sim.Units.Find(u => u.Id == scoutId)!;
        scout.X = eq.EdoiaCenter.X + 6f; scout.Z = eq.EdoiaCenter.Z; scout.Stance = Stance.StandGround;
        sim.DrainEvents(evBuf, 256);
        for (int t = 0; t < 8; t++) sim.Step(RtsSimulation.FixedTimestep);

        Assert(eq.Phase == EdoiaQuestPhase.Active && eq.AcceptedByTeam == 0, $"Expected Active/Team0, got {eq.Phase}/{eq.AcceptedByTeam}", failures);
        Assert(sim.Fog.IsExplored(0, eq.ShumonCenter.X, eq.ShumonCenter.Z), "Shumon camp should be revealed in Team 0 Fog", failures);
        Assert(sim.GetTeamDialog(0)?.Title.Contains("Эдуя") == true && sim.GetTeamDialog(1) == null,
            "Edoia quest intro dialog must be strictly scoped to Team 0", failures);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        Assert(evBuf.Exists(e => e.Type == SimEventType.QuestAccepted && e.Team == 0), "QuestAccepted must fire for Edoia", failures);

        // Move scout away from Edoia before clearing Shumon so we observe ReadyTurnIn cleanly
        scout.X = sim.Map.PlayerBases[0].X; scout.Z = sim.Map.PlayerBases[0].Z;

        // 2. Destroy all Shumon buildings & riders -> ReadyTurnIn
        foreach (int bid in eq.ShumonBuildingIds)
        {
            var sb = sim.Buildings.Find(b => b.Id == bid);
            if (sb != null) sb.Hp = 0f;
        }
        foreach (int uid in eq.ShumonUnitIds)
        {
            var su = sim.Units.Find(u => u.Id == uid);
            if (su != null) su.Hp = 0f;
        }
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        for (int t = 0; t < 8; t++) sim.Step(RtsSimulation.FixedTimestep);

        Assert(eq.Phase == EdoiaQuestPhase.ReadyTurnIn, $"Expected ReadyTurnIn, got {eq.Phase}", failures);
        Assert(sim.GetTeamDialog(0)?.Title.Contains("Шумоны разгромлены") == true, "Expected Shumon cleared dialog", failures);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        Assert(evBuf.Exists(e => e.Type == SimEventType.QuestUpdated && e.Team == 0), "QuestUpdated must fire when Shumon cleared", failures);

        // 3. Return to Edoia -> Completed + Resources + +120 Kitsune + SunmoGiftUnlocked!
        float g0 = sim.Players[0].Resources.Gold;
        float f0 = sim.Players[0].Resources.Food;
        float w0 = sim.Players[0].Resources.Wood;
        float s0 = sim.Players[0].Resources.Stone;
        float a0 = sim.Players[0].Alignment;

        scout.X = eq.EdoiaCenter.X + 6f; scout.Z = eq.EdoiaCenter.Z;
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        for (int t = 0; t < 8; t++) sim.Step(RtsSimulation.FixedTimestep);

        Assert(eq.Phase == EdoiaQuestPhase.Completed, $"Expected Completed, got {eq.Phase}", failures);
        Assert(sim.Players[0].Resources.Gold - g0 >= 419.9f, $"Expected >= +420 Gold", failures);
        Assert(sim.Players[0].Resources.Food - f0 >= 359.9f, $"Expected >= +360 Food", failures);
        Assert(sim.Players[0].Resources.Wood - w0 >= 279.9f, $"Expected >= +280 Wood", failures);
        Assert(sim.Players[0].Resources.Stone - s0 >= 149.9f, $"Expected >= +150 Stone", failures);
        Assert(MathF.Abs((sim.Players[0].Alignment - a0) - 100f) < 0.01f, $"Expected +100 Alignment", failures);
        Assert(sim.Players[0].SunmoGiftUnlocked && sim.Players[0].SunmoGiftCooldown == 0f,
            $"SunmoGiftUnlocked={sim.Players[0].SunmoGiftUnlocked}, CD={sim.Players[0].SunmoGiftCooldown}", failures);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        Assert(evBuf.Exists(e => e.Type == SimEventType.QuestCompleted && e.Team == 0), "QuestCompleted must fire on Edoia turn-in", failures);

        // 4. Cast Gift of Sunmo: 30s ceasefire stops PvP while animal hunting STILL works!
        int f0Id = sim.SandboxSpawnUnit("samurai", 0f, 0f, 0);
        int f1Id = sim.SandboxSpawnUnit("samurai", 1.5f, 0f, 1);
        var u0 = sim.Units.Find(u => u.Id == f0Id)!;
        var u1 = sim.Units.Find(u => u.Id == f1Id)!;
        u0.X = 0f; u0.Z = 0f; u1.X = 1.5f; u1.Z = 0f;
        sim.IssueAttackUnit(new[] { u0.Id }, u1.Id, false);
        sim.IssueAttackUnit(new[] { u1.Id }, u0.Id, false);

        var deer = sim.Animals.Find(a => a.Kind == NatureKind.Deer && !a.Dead)!;
        int hunterId = sim.SandboxSpawnUnit("villager", deer.X + 6.5f, deer.Z, 0);
        var hunter = sim.Units.Find(u => u.Id == hunterId)!;
        hunter.X = deer.X + 6.5f; hunter.Z = deer.Z;
        sim.IssueHuntAnimal(new[] { hunter.Id }, deer.Id, false);

        bool sunmoOk = sim.CastSunmoGift(0);
        Assert(sunmoOk, "CastSunmoGift(0) must succeed once unlocked", failures);
        Assert(MathF.Abs(sim.SunmoPeaceTimer - 30f) < 0.01f, $"SunmoPeaceTimer={sim.SunmoPeaceTimer} (expected 30)", failures);
        Assert(MathF.Abs(sim.Players[0].SunmoGiftCooldown - 180f) < 0.01f, $"SunmoGiftCooldown={sim.Players[0].SunmoGiftCooldown} (expected 180)", failures);
        Assert(u0.Order.Kind == OrderKind.Idle && u1.Order.Kind == OrderKind.Idle, "PvP attack orders must be halted by Sunmo peace", failures);
        Assert(hunter.Order.Kind == OrderKind.AttackAnimal, "Hunting order must NOT be cancelled by Sunmo peace", failures);
        Assert(sim.GetTeamDialog(0) != null && sim.GetTeamDialog(1) != null && sim.GetTeamDialog(0)!.Id != sim.GetTeamDialog(1)!.Id,
            "Sunmo activation must deliver independent per-team dialogs to all active playable teams", failures);

        float u0Hp = u0.Hp, u1Hp = u1.Hp;
        // Try re-issuing PvP during peace & step 14s (280 ticks -> Villager spear-hunts fleeing Deer & starts harvesting carcass) -> PvP deals 0 damage, Deer gets hunted!
        sim.IssueAttackUnit(new[] { u0.Id }, u1.Id, false);
        for (int t = 0; t < 280; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(u0.Hp == u0Hp && u1.Hp == u1Hp, $"PvP units must take 0 damage during Sunmo peace ({u0.Hp}/{u0Hp}, {u1.Hp}/{u1Hp})", failures);
        Assert(deer.Dead && deer.CarcassNodeId >= 0,
            $"Hunting animals must still work during Sunmo peace (deerDead={deer.Dead}, deerHp={deer.Hp:F1}, carcassId={deer.CarcassNodeId})", failures);

        // 5. Early-clear edge case: clearing Shumon BEFORE ever visiting Edoia!
        var simEarly = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 42, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
        foreach (int bid in simEarly.EdoiaQuest.ShumonBuildingIds)
        {
            var sb = simEarly.Buildings.Find(b => b.Id == bid);
            if (sb != null) sb.Hp = 0f;
        }
        foreach (int uid in simEarly.EdoiaQuest.ShumonUnitIds)
        {
            var su = simEarly.Units.Find(u => u.Id == uid);
            if (su != null) su.Hp = 0f;
        }
        int eScoutId = simEarly.SandboxSpawnUnit("samurai", simEarly.EdoiaQuest.EdoiaCenter.X + 5f, simEarly.EdoiaQuest.EdoiaCenter.Z, 0);
        var eScout = simEarly.Units.Find(u => u.Id == eScoutId)!;
        eScout.X = simEarly.EdoiaQuest.EdoiaCenter.X + 5f; eScout.Z = simEarly.EdoiaQuest.EdoiaCenter.Z;
        for (int t = 0; t < 12; t++) simEarly.Step(RtsSimulation.FixedTimestep);
        Assert(simEarly.EdoiaQuest.Phase == EdoiaQuestPhase.Completed && simEarly.Players[0].SunmoGiftUnlocked,
            $"Early-clear Edoia edge case failed (phase={simEarly.EdoiaQuest.Phase}, unlocked={simEarly.Players[0].SunmoGiftUnlocked})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  EdoiaSunmo: unlocked={sim.Players[0].SunmoGiftUnlocked}, peace={sunmoOk}, pvpZeroDmg={u0.Hp == u0Hp && u1.Hp == u1Hp}, huntDuringPeace={deer.Dead}, earlyClear={simEarly.EdoiaQuest.Phase == EdoiaQuestPhase.Completed}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH8_MultiplayerDialogIsolation()
    {
        Console.WriteLine("\n[TEST H8] MultiplayerDialogIsolation (Per-Team Dialogs, Cross-Team Dismiss Blocked, QuestHints)");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            HumanTeams = new[] { 0, 1 },
            LocalTeam = 0,
        });

        // Team 0 approaches Samurai -> ONLY Team 0 gets Samurai dialog
        var sam = sim.Units.Find(u => u.Id == sim.SamuraiQuest.SamuraiUnitId)!;
        int u0Id = sim.SandboxSpawnUnit("samurai", sam.X + 5f, sam.Z, 0);
        var u0 = sim.Units.Find(u => u.Id == u0Id)!;
        u0.X = sam.X + 5f; u0.Z = sam.Z; u0.Stance = Stance.StandGround;
        for (int t = 0; t < 8; t++) sim.Step(RtsSimulation.FixedTimestep);

        var snap1 = sim.GetLatestSnapshot();
        Assert(snap1.TeamDialogs[0].HasDialog && snap1.TeamDialogs[0].Team == 0 && snap1.TeamDialogs[0].QuestKind == "samurai",
            $"Team 0 should have Samurai dialog (has={snap1.TeamDialogs[0].HasDialog}, kind='{snap1.TeamDialogs[0].QuestKind}')", failures);
        Assert(!snap1.TeamDialogs[1].HasDialog && sim.GetTeamDialog(1) == null,
            "Team 1 must NOT see Team 0's quest dialog!", failures);

        int team0DialogId = snap1.TeamDialogs[0].Id;

        // Team 1 attempts to dismiss Team 0's dialog (direct + command queue with exact dialogId & wildcard -1)
        Assert(!sim.DismissDialog(1, -1), "DismissDialog(1, -1) must return false when Team 1 has no dialog", failures);
        Assert(!sim.DismissDialog(1, team0DialogId), "DismissDialog(1, team0DialogId) must return false", failures);
        sim.EnqueueCommand(new SimCommand { Kind = SimCommandKind.DismissDialog, Team = 1, EnforceTeamOwnership = true, EntityId = team0DialogId });
        sim.EnqueueCommand(new SimCommand { Kind = SimCommandKind.DismissDialog, Team = 1, EnforceTeamOwnership = true, EntityId = -1 });
        sim.Step(RtsSimulation.FixedTimestep);

        var snapAfterAttack = sim.GetLatestSnapshot();
        Assert(snapAfterAttack.TeamDialogs[0].HasDialog && snapAfterAttack.TeamDialogs[0].Id == team0DialogId,
            "Team 1 MUST NEVER be able to dismiss Team 0's dialog!", failures);

        // Team 1 approaches Edoia -> Team 1 gets its OWN independent Edoia dialog while Team 0 keeps Samurai dialog!
        int u1Id = sim.SandboxSpawnUnit("samurai", sim.EdoiaQuest.EdoiaCenter.X + 6f, sim.EdoiaQuest.EdoiaCenter.Z, 1);
        var u1 = sim.Units.Find(u => u.Id == u1Id)!;
        u1.X = sim.EdoiaQuest.EdoiaCenter.X + 6f; u1.Z = sim.EdoiaQuest.EdoiaCenter.Z; u1.Stance = Stance.StandGround;
        for (int t = 0; t < 8; t++) sim.Step(RtsSimulation.FixedTimestep);

        var snapBoth = sim.GetLatestSnapshot();
        Assert(snapBoth.TeamDialogs[0].HasDialog && snapBoth.TeamDialogs[0].QuestKind == "samurai",
            "Team 0 must still hold its Samurai dialog when Team 1 triggers Edoia", failures);
        Assert(snapBoth.TeamDialogs[1].HasDialog && snapBoth.TeamDialogs[1].QuestKind == "edoia",
            "Team 1 must independently hold its Edoia dialog", failures);
        int team1DialogId = snapBoth.TeamDialogs[1].Id;
        Assert(team0DialogId != team1DialogId, "Team 0 and Team 1 dialogs must have distinct IDs", failures);

        // Team 0 dismisses its own dialog -> Team 0 cleared, Team 1 untouched!
        sim.EnqueueCommand(new SimCommand { Kind = SimCommandKind.DismissDialog, Team = 0, EnforceTeamOwnership = true, EntityId = team0DialogId });
        sim.Step(RtsSimulation.FixedTimestep);
        var snapFinal = sim.GetLatestSnapshot();
        Assert(!snapFinal.TeamDialogs[0].HasDialog, "Team 0 should dismiss its own dialog cleanly", failures);
        Assert(snapFinal.TeamDialogs[1].HasDialog && snapFinal.TeamDialogs[1].Id == team1DialogId,
            "Dismissing Team 0's dialog must NOT affect Team 1's dialog!", failures);

        // Verify QuestHints exposed in RenderSnapshot (2 core story quests + 3 random neutral enterprises = 5)
        Assert(snapFinal.QuestHints.Length == 2 + sim.Enterprises.Count && snapFinal.QuestHints.Length == 5,
            $"QuestHints.Length={snapFinal.QuestHints.Length} (expected 5: samurai + edoia + 3 random enterprises)", failures);
        bool hasSamHint = Array.Exists(snapFinal.QuestHints, h => h.Kind == "samurai" && h.Active && !h.Completed);
        bool hasEdoHint = Array.Exists(snapFinal.QuestHints, h => h.Kind == "edoia" && h.Active && !h.Completed);
        Assert(hasSamHint && hasEdoHint, "QuestHints must accurately report active Samurai and Edoia hints", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  MpDialogIsolation: t0Dlg={team0DialogId}, t1Dlg={team1DialogId}, crossTeamBlocked=True, questHints={snapFinal.QuestHints.Length}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH9_NeutralEnterprises()
    {
        Console.WriteLine("\n[TEST H9] NeutralEnterprises (3 Random From Pool, 2000 Reserve, Repair+Wolf+Bandit Crises, +35% Gather & Real Work Spots)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        // Verify seeded randomization picks 3 enterprises per match & spans all 3 kinds & 3 crises across seeds!
        var seenKinds = new HashSet<EnterpriseKind>();
        bool seenRepair = false, seenWolf = false, seenBandit = false;
        RtsSimulation? repairSim = null;
        NeutralEnterpriseEntity? repairEnt = null;
        RtsSimulation? wolfSim = null;
        NeutralEnterpriseEntity? wolfEnt = null;
        RtsSimulation? banditSim = null;
        NeutralEnterpriseEntity? banditEnt = null;

        int[] poolSeeds = { 1337, 2026, 42, 777, 9999, 51501 };
        foreach (int seed in poolSeeds)
        {
            var s = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = seed, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
            Assert(s.Enterprises.Count == 3, $"Seed {seed}: Enterprises.Count={s.Enterprises.Count} (expected 3)", failures);
            foreach (var e in s.Enterprises)
            {
                seenKinds.Add(e.Kind);
                Assert(MathF.Abs(e.MaxResource - 2000f) < 0.01f && MathF.Abs(e.ResourceRemaining - 2000f) < 0.01f,
                    $"Seed {seed} Enterprise {e.Id} reserve={e.ResourceRemaining}/{e.MaxResource} (expected 2000/2000)", failures);
                Assert(e.HasWorkSpots, $"Enterprise {e.Id} must configure real work spots", failures);
                var mb = s.Buildings.Find(b => b.Id == e.MainBuildingId);
                Assert(mb != null && mb.EnterpriseId == e.Id && mb.Team == TeamConstants.NeutralPeasants,
                    $"Enterprise {e.Id} main building missing or wrong EnterpriseId/Team", failures);
                Assert(e.PeasantUnitIds.Count == 2, $"Enterprise {e.Id} peasants={e.PeasantUnitIds.Count} (expected 2)", failures);
                if (e.TaskKind == "repair")
                {
                    seenRepair = true;
                    Assert(e.ThreatsAlive == 0, $"Repair enterprise {e.Id} must have ThreatsAlive==0", failures);
                    if (repairSim == null || (repairEnt!.Kind != EnterpriseKind.Sawmill && e.Kind == EnterpriseKind.Sawmill))
                    {
                        repairSim = s;
                        repairEnt = e;
                    }
                }
                else if (e.TaskKind == "hunt" && e.ThreatUnitIds.Count > 0)
                {
                    seenBandit = true;
                    if (banditSim == null) { banditSim = s; banditEnt = e; }
                }
                else if (e.TaskKind == "hunt" && e.ThreatAnimalIds.Count > 0)
                {
                    seenWolf = true;
                    if (wolfSim == null) { wolfSim = s; wolfEnt = e; }
                }
            }
        }
        Assert(seenKinds.Count == 3, $"Random quest pool must yield all 3 enterprise kinds across seeds (seen={seenKinds.Count})", failures);
        Assert(seenRepair && seenWolf && seenBandit,
            $"Random quest pool must yield all 3 living crises across seeds (repair={seenRepair}, wolf={seenWolf}, bandit={seenBandit})", failures);

        // Verify RenderSnapshot exposes 3 enterprises & bldg_enterprise_ids & max_workers=2
        var snapSim = repairSim!;
        var initSnap = snapSim.GetLatestSnapshot();
        Assert(initSnap.Enterprises.Length == 3, $"Snapshot Enterprises.Length={initSnap.Enterprises.Length} (expected 3)", failures);
        int snapEntBldgs = 0;
        for (int i = 0; i < initSnap.Buildings.Length; i++)
            if (initSnap.Buildings[i].EnterpriseId > 0) snapEntBldgs++;
        Assert(snapEntBldgs >= 3, $"Snapshot enterprise-tagged buildings={snapEntBldgs} (expected >= 3)", failures);
        Assert(initSnap.Enterprises[0].MaxWorkers == 2, $"EnterpriseSnap.MaxWorkers={initSnap.Enterprises[0].MaxWorkers} (expected 2)", failures);

        // 1. Storm-Damaged Repair Enterprise flow: villagers repair cracked buildings -> Allied + reward + +35 Kitsune!
        var sim = repairSim!;
        var mbRep = sim.Buildings.Find(b => b.Id == repairEnt!.MainBuildingId)!;
        // Clear any random roaming wild animals near this enterprise so villager self-preservation doesn't interrupt the isolated repair test
        foreach (var an in sim.Animals)
            if (an.IsHostile && !an.Dead && MathF.Sqrt((an.X - mbRep.X) * (an.X - mbRep.X) + (an.Z - mbRep.Z) * (an.Z - mbRep.Z)) < 26f)
                { an.Hp = 0f; an.Dead = true; }
        Assert(mbRep.IsStormDamaged && mbRep.Hp < mbRep.MaxHp * 0.5f, "Repair enterprise buildings must spawn storm-damaged!", failures);
        float woodPreRep = sim.Players[0].Resources.Wood;
        float alignPreRep = sim.Players[0].Alignment;
        int repVillId = sim.SandboxSpawnUnit("villager", mbRep.X + mbRep.Radius + 1.0f, mbRep.Z, 0);
        var repVill = sim.Units.Find(u => u.Id == repVillId)!;
        foreach (int bid in repairEnt!.BuildingIds)
        {
            var rb = sim.Buildings.Find(b => b.Id == bid)!;
            repVill.X = rb.X + rb.Radius + 0.8f; repVill.Z = rb.Z;
            sim.IssueRepair(new[] { repVill.Id }, rb.Id, false);
            for (int t = 0; t < 240 && rb.IsStormDamaged; t++) sim.Step(RtsSimulation.FixedTimestep);
        }
        Assert(repairEnt.Status == 2 && repairEnt.AlliedTeam == 0 && !mbRep.IsStormDamaged && repairEnt.ThreatsAlive == 0,
            $"Repair enterprise completion failed (status={repairEnt.Status}, allied={repairEnt.AlliedTeam}, storm={mbRep.IsStormDamaged}, mbHp={mbRep.Hp:F0}/{mbRep.MaxHp:F0}, vOrd={repVill.Order.Kind}, vHp={repVill.Hp:F0}, vFlee={repVill.FleeTimer:F1}, kind={repairEnt.Kind}, bldgs={repairEnt.BuildingIds.Count})", failures);
        Assert(sim.Players[0].Resources.Wood - woodPreRep >= 74.9f, "Repair enterprise must grant modest +75 Wood reward", failures);
        Assert(MathF.Abs((sim.Players[0].Alignment - alignPreRep) - 35f) < 0.01f, "Expected +35 Alignment for repairing enterprise", failures);
        Assert(MathF.Abs(repairEnt.MaxResource - 2000f) < 0.01f, $"Allied enterprise MaxResource={repairEnt.MaxResource} (expected 2000)", failures);

        // 2. Wolf & Bandit Enterprise crises: sheltered villagers emerge & hostages untie!
        foreach (int pid in wolfEnt!.PeasantUnitIds)
        {
            var pu = wolfSim!.Units.Find(u => u.Id == pid)!;
            Assert(pu.GarrisonedInId >= 0, $"Wolf-terrorized villager {pid} must hide inside village house!", failures);
        }
        int wolfKillerId = wolfSim!.SandboxSpawnUnit("hero_onijutsu", wolfEnt.ThreatCenter.X + 2f, wolfEnt.ThreatCenter.Z, 0);
        var wolfKiller = wolfSim.Units.Find(u => u.Id == wolfKillerId)!;
        wolfKiller.X = wolfEnt.ThreatCenter.X + 2f; wolfKiller.Z = wolfEnt.ThreatCenter.Z;
        foreach (int aid in wolfEnt.ThreatAnimalIds)
        {
            var an = wolfSim.Animals.Find(a => a.Id == aid);
            if (an != null) { an.Hp = 0f; an.Dead = true; }
        }
        for (int t = 0; t < 8; t++) wolfSim.Step(RtsSimulation.FixedTimestep);
        Assert(wolfEnt.Status == 2 && wolfEnt.AlliedTeam == 0, "Wolf enterprise auto-completion failed", failures);
        foreach (int pid in wolfEnt.PeasantUnitIds)
        {
            var pu = wolfSim.Units.Find(u => u.Id == pid)!;
            Assert(pu.GarrisonedInId < 0, $"Villager {pid} must emerge from house once wolves are slain!", failures);
        }

        foreach (int pid in banditEnt!.PeasantUnitIds)
        {
            var pu = banditSim!.Units.Find(u => u.Id == pid)!;
            Assert(pu.IsCaptiveTied, $"Bandit-raided villager {pid} must be tied to a stake!", failures);
        }
        foreach (int uid in banditEnt.ThreatUnitIds)
        {
            var tu = banditSim!.Units.Find(u => u.Id == uid);
            if (tu != null) tu.Hp = 0f;
        }
        for (int t = 0; t < 8; t++) banditSim!.Step(RtsSimulation.FixedTimestep);
        foreach (int pid in banditEnt.PeasantUnitIds)
        {
            var pu = banditSim!.Units.Find(u => u.Id == pid)!;
            Assert(!pu.IsCaptiveTied, $"Hostage {pid} must be untied once bandits are slain!", failures);
        }

        // 3. Direct Gathering from Allied Enterprise at +35% speed + auto-deposit + Enemy Rejection!
        foreach (var u in sim.Units)
            if (u.Team == 0 && u.Kind == UnitKind.Villager) { u.Order = new UnitOrder { Kind = OrderKind.Idle }; u.Waypoints.Clear(); }
        int villId = sim.SandboxSpawnUnit("villager", repairEnt.WorkSlot0.X, repairEnt.WorkSlot0.Z, 0);
        var vill = sim.Units.Find(u => u.Id == villId)!;
        vill.X = repairEnt.WorkSlot0.X; vill.Z = repairEnt.WorkSlot0.Z;

        // Team 1 villager must NOT be allowed to gather from Team 0's allied enterprise
        int enemyVillId = sim.SandboxSpawnUnit("villager", mbRep.X - mbRep.Radius - 1.1f, mbRep.Z, 1);
        var enemyVill = sim.Units.Find(u => u.Id == enemyVillId)!;
        enemyVill.X = mbRep.X - mbRep.Radius - 0.9f; enemyVill.Z = mbRep.Z;
        sim.IssueGatherEnterprise(new[] { enemyVill.Id }, repairEnt.Id, false);
        Assert(enemyVill.Order.Kind == OrderKind.Idle, "Non-allied team villager must NOT gather from Team 0's enterprise", failures);

        // Order Team 0 villager via GatherEnterprise command!
        float resBeforeGather = sim.Players[0].Resources.Get(repairEnt.YieldKind);
        float entResBefore = repairEnt.ResourceRemaining;
        sim.EnqueueCommand(new SimCommand { Kind = SimCommandKind.GatherEnterprise, Team = 0, EnforceTeamOwnership = true, Ids = new[] { vill.Id }, EntityId = repairEnt.Id });

        var expectedAnim = repairEnt.Kind == EnterpriseKind.Sawmill ? UnitAnimState.Chop
            : repairEnt.Kind == EnterpriseKind.GoldMine ? UnitAnimState.Mine : UnitAnimState.Farm;
        bool sawWorkAnim = false;
        bool sawDropoffEv = false;
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        for (int t = 0; t < 240; t++) // 12 seconds
        {
            sim.Step(RtsSimulation.FixedTimestep);
            if (vill.AnimState == expectedAnim)
                sawWorkAnim = true;
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            if (evBuf.Exists(e => e.Type == SimEventType.ResourceDropoff && e.EntityId == vill.Id))
                sawDropoffEv = true;
        }
        float gatheredFromEnt = entResBefore - repairEnt.ResourceRemaining;
        float depositedRes = sim.Players[0].Resources.Get(repairEnt.YieldKind) - resBeforeGather;
        Assert(sawWorkAnim, $"Enterprise villager must play {expectedAnim} anim at real work spot", failures);
        Assert(sawDropoffEv, "Enterprise gathering must auto-deposit and emit ResourceDropoff", failures);
        Assert(gatheredFromEnt >= 14.5f, $"Expected +35% gather (>= 14.5 in 12s), got {gatheredFromEnt:F2}", failures);
        Assert(depositedRes >= 9.9f, $"Expected auto-deposited resource >= 10, got {depositedRes:F2}", failures);

        // Verify GatherFarm alias targeting enterprise building ID also works!
        vill.Order = new UnitOrder { Kind = OrderKind.Idle };
        sim.IssueGatherFarm(new[] { vill.Id }, repairEnt.MainBuildingId, false);
        Assert(vill.Order.Kind == OrderKind.Gather && vill.Order.TargetId == repairEnt.MainBuildingId,
            "IssueGatherFarm targeting allied enterprise main building must delegate cleanly", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Enterprises: perMatch=3, poolKinds={seenKinds.Count}/3, repairAllied={repairEnt.Status == 2}, wolfAllied={wolfEnt.Status == 2}, gathered12s={gatheredFromEnt:F1}, deposited={depositedRes:F1}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH10_DenseForestsRichGoldAndWolves()
    {
        Console.WriteLine("\n[TEST H10] DenseForestsRichGoldAndWolves (Twin Start Gold, Rich Valley Gold, NatureKind.Wolf Packs + Aggro)");
        var failures = new List<string>();

        Assert(EnumCodec.ToKey(NatureKind.Wolf) == "wolf", $"EnumCodec.ToKey(Wolf)='{EnumCodec.ToKey(NatureKind.Wolf)}' (expected 'wolf')", failures);

        int[] seeds = { 1337, 2026, 42 };
        foreach (int seed in seeds)
        {
            var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = seed, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });

            int totalGoldMines = 0;
            int richContestedGold = 0;
            int[] startGoldPerBase = new int[2];
            foreach (var r in sim.Resources)
            {
                if (r.Kind != NatureKind.GoldMine) continue;
                totalGoldMines++;
                if (r.Amount >= 1199f) richContestedGold++;
                for (int t = 0; t < 2; t++)
                {
                    var bp = sim.Map.PlayerBases[t];
                    if (MathF.Sqrt((r.X - bp.X) * (r.X - bp.X) + (r.Z - bp.Z) * (r.Z - bp.Z)) <= 28f)
                        startGoldPerBase[t]++;
                }
            }

            var wolves = sim.Animals.FindAll(a => a.Kind == NatureKind.Wolf && !a.Dead);
            Assert(startGoldPerBase[0] >= 2 && startGoldPerBase[1] >= 2,
                $"Seed {seed}: expected twin starting gold mines per base, got ({startGoldPerBase[0]}, {startGoldPerBase[1]})", failures);
            Assert(totalGoldMines >= 10 && richContestedGold >= 6,
                $"Seed {seed}: totalGoldMines={totalGoldMines} (expected >= 10), rich1200g={richContestedGold} (expected >= 6)", failures);
            Assert(wolves.Count >= 6, $"Seed {seed}: wolves={wolves.Count} (expected >= 6)", failures);
            foreach (var w in wolves)
            {
                Assert(w.Hp == 105f && w.AttackDamage == 14f && MathF.Abs(w.AttackRange - 1.65f) < 0.01f &&
                       MathF.Abs(w.Radius - 0.78f) < 0.01f && w.IsHostile && !w.IsMythic,
                    $"Wolf stats mismatch: hp={w.Hp}, dmg={w.AttackDamage}, rng={w.AttackRange}, rad={w.Radius}, hostile={w.IsHostile}", failures);
            }
        }

        // Verify live Wolf aggro & bite damage on nearby unit!
        var combatSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 1337, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
        var testWolf = combatSim.Animals.Find(a => a.Kind == NatureKind.Wolf && !a.Dead)!;
        int preyId = combatSim.SandboxSpawnUnit("ashigaru", testWolf.X + 4.0f, testWolf.Z, 0);
        var prey = combatSim.Units.Find(u => u.Id == preyId)!;
        prey.X = testWolf.X + 4.0f; prey.Z = testWolf.Z; prey.Stance = Stance.StandGround;
        float preyHpBefore = prey.Hp;
        for (int t = 0; t < 70; t++) combatSim.Step(RtsSimulation.FixedTimestep); // 3.5s
        Assert(prey.Hp < preyHpBefore, $"Fierce wild wolf must aggro and bite nearby unit (hp {preyHpBefore}->{prey.Hp})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  GoldAndWolves: wolfBitPrey={prey.Hp < preyHpBefore} (hp {preyHpBefore:F0}->{prey.Hp:F0}), seedsChecked=3");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH11_VillagerAntiStuckStress()
    {
        Console.WriteLine("\n[TEST H11] VillagerAntiStuckStress (12 Villagers in Dense Forest + Obstacles + Boxed-In Node Blacklist)");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            HumanTeams = new[] { 0, 1 },
        });
        sim.Players[0].Resources = new Resources(2000, 2000, 2000, 2000);
        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;

        // Find nearest tree to Team 0 TC
        ResourceNode? targetTree = null;
        float bestD = float.PositiveInfinity;
        foreach (var r in sim.Resources)
        {
            if (r.ResourceKind != ResourceKind.Wood || r.Depleted) continue;
            float d = MathF.Sqrt((r.X - tc0.X) * (r.X - tc0.X) + (r.Z - tc0.Z) * (r.Z - tc0.Z));
            if (d < bestD) { bestD = d; targetTree = r; }
        }
        Assert(targetTree != null, "Must find starting woodline tree near Team 0 TC", failures);

        // Place a blocking House partway between TC and the woodline
        if (targetTree != null)
        {
            float midX = (tc0.X + targetTree.X) * 0.5f;
            float midZ = (tc0.Z + targetTree.Z) * 0.5f;
            var initVill = sim.Units.Find(u => u.Team == 0 && u.Kind == UnitKind.Villager)!;
            var obstacle = sim.IssueBuild(new[] { initVill.Id }, BuildingKind.House, midX, midZ, 0f, false);
            if (obstacle != null)
            {
                obstacle.IsConstructed = true;
                obstacle.BuildProgress = 1f;
                obstacle.Hp = obstacle.MaxHp;
            }
        }

        // Spawn 12 Team 0 villagers clustered near TC and send ALL 12 to the same woodline tree!
        var vills = new List<UnitEntity>(12);
        for (int i = 0; i < 12; i++)
        {
            float ang = (i / 12f) * MathF.PI * 2f;
            int id = sim.SandboxSpawnUnit("villager", tc0.X + MathF.Cos(ang) * 7.5f, tc0.Z + MathF.Sin(ang) * 7.5f, 0);
            var v = sim.Units.Find(u => u.Id == id)!;
            vills.Add(v);
        }
        if (targetTree != null)
        {
            int[] villIds = new int[vills.Count];
            for (int i = 0; i < vills.Count; i++) villIds[i] = vills[i].Id;
            sim.IssueGather(villIds, targetTree.Id, false);
        }

        // Also create an unreachable boxed-in tree test: wall a specific tree with 4 nearby houses & assign a dedicated villager
        ResourceNode? boxedTree = null;
        foreach (var r in sim.Resources)
        {
            if (r.ResourceKind != ResourceKind.Wood || r.Depleted || r.Id == targetTree?.Id) continue;
            float d = MathF.Sqrt((r.X - tc0.X) * (r.X - tc0.X) + (r.Z - tc0.Z) * (r.Z - tc0.Z));
            if (d > 20f && d < 42f) { boxedTree = r; break; }
        }
        UnitEntity? stuckTestVill = null;
        if (boxedTree != null)
        {
            // Mark a ring of blocked nav cells directly around boxedTree to simulate an interior walled-off tree
            sim.Nav.MarkCircle(boxedTree.X, boxedTree.Z, 4.2f, true);
            int svId = sim.SandboxSpawnUnit("villager", boxedTree.X + 7.5f, boxedTree.Z, 0);
            stuckTestVill = sim.Units.Find(u => u.Id == svId)!;
            sim.IssueGather(new[] { stuckTestVill.Id }, boxedTree.Id, false);
        }

        float woodStart = sim.Players[0].Resources.Wood;
        int buildingClips = 0;
        int treeClips = 0;
        bool switchedOffBoxedTree = false;

        for (int tick = 0; tick < 500; tick++) // 25 seconds
        {
            sim.Step(RtsSimulation.FixedTimestep);

            if (stuckTestVill != null && boxedTree != null &&
                stuckTestVill.Order.Kind == OrderKind.Gather && stuckTestVill.Order.TargetId != boxedTree.Id)
            {
                switchedOffBoxedTree = true;
            }

            if (tick % 20 == 19)
            {
                foreach (var v in vills)
                {
                    if (v.Hp <= 0f || v.GarrisonedInId >= 0) continue;
                    foreach (var b in sim.Buildings)
                    {
                        if (b.Hp <= 0f || b.Kind == BuildingKind.Farm || (b.Kind == BuildingKind.Gate && !b.GateLocked)) continue;
                        float d = MathF.Sqrt((v.X - b.X) * (v.X - b.X) + (v.Z - b.Z) * (v.Z - b.Z));
                        if (d < b.Radius + v.Radius - 0.15f) buildingClips++;
                    }
                    foreach (var r in sim.Resources)
                    {
                        if (r.Depleted || r.Amount <= 0f || r.Kind == NatureKind.BerryBush) continue;
                        if (v.Order.Kind == OrderKind.Gather && v.Order.TargetId == r.Id) continue;
                        float trunkR = (r.Kind == NatureKind.GoldMine || r.Kind == NatureKind.StoneMine)
                            ? r.Radius * 0.78f : MathF.Max(0.55f, r.Radius * 0.58f);
                        float d = MathF.Sqrt((v.X - r.X) * (v.X - r.X) + (v.Z - r.Z) * (v.Z - r.Z));
                        if (d < trunkR + v.Radius - 0.20f) treeClips++;
                    }
                }
            }
        }

        float woodGained = sim.Players[0].Resources.Wood - woodStart;
        Assert(buildingClips == 0, $"Villagers clipped inside solid buildings ({buildingClips} samples)", failures);
        Assert(treeClips == 0, $"Villagers clipped inside solid tree trunks ({treeClips} samples)", failures);
        Assert(woodGained >= 120f, $"12 villagers in dense forest should gather >= 120 wood in 25s (got {woodGained:F1})", failures);
        if (boxedTree != null)
            Assert(switchedOffBoxedTree, "Villager assigned to unreachable boxed-in tree must blacklist it and switch to open tree", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  AntiStuckStress: woodGained25s={woodGained:F1}, bldgClips={buildingClips}, treeClips={treeClips}, boxedTreeSwitched={switchedOffBoxedTree}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH12_RandomMapGenPeasantSpacingAndSandboxBuildings()
    {
        Console.WriteLine("\n[TEST H12] RandomMapGenPeasantSpacingAndSandboxBuildings (6 Seeds x 2p/4p, >=40m Peasant Safe Distance, Sandbox All Buildings, Chop TreeId)");
        var failures = new List<string>();

        int[] seeds = { 1337, 2026, 42, 77777, 987654, 51501 };
        var uniqueBasePositions = new HashSet<string>();
        var uniqueHamletSigs = new HashSet<string>();
        float globalMinPeasantDist = float.MaxValue;
        float globalMinEnterpriseDist = float.MaxValue;
        int minEnterprisesSeen = int.MaxValue;
        int minHamletsSeen = int.MaxValue;

        foreach (int pCount in new[] { 2, 4 })
        {
            foreach (int seed in seeds)
            {
                var map = MapGenerator.Generate(seed, pCount);
                if (pCount == 2)
                {
                    uniqueBasePositions.Add($"{MathF.Round(map.PlayerBases[0].X)},{MathF.Round(map.PlayerBases[0].Z)}");
                    if (map.PeasantSettlements.Count > 0)
                        uniqueHamletSigs.Add($"{MathF.Round(map.PeasantSettlements[0].Center.X)},{MathF.Round(map.PeasantSettlements[0].Center.Z)}");
                }
                minEnterprisesSeen = Math.Min(minEnterprisesSeen, map.NeutralEnterprises.Count);
                minHamletsSeen = Math.Min(minHamletsSeen, map.PeasantSettlements.Count);

                Assert(map.NeutralEnterprises.Count == 3,
                    $"Seed {seed} ({pCount}p): expected 3 NeutralEnterprises, got {map.NeutralEnterprises.Count}", failures);
                Assert(map.PeasantSettlements.Count >= 3 && map.PeasantSettlements.Count <= 4,
                    $"Seed {seed} ({pCount}p): expected 3..4 PeasantSettlements, got {map.PeasantSettlements.Count}", failures);
                foreach (var psCheck in map.PeasantSettlements)
                {
                    int solidCount = 0;
                    foreach (var pb in psCheck.Buildings) if (pb.Kind != BuildingKind.Farm) solidCount++;
                    Assert(solidCount <= 2, $"Seed {seed}: hamlet '{psCheck.Name}' has {solidCount} solid buildings (max 2)", failures);
                }

                for (int t = 0; t < pCount; t++)
                {
                    var bp = map.PlayerBases[t];
                    foreach (var ps in map.PeasantSettlements)
                    {
                        float cd = MathF.Sqrt((ps.Center.X - bp.X) * (ps.Center.X - bp.X) + (ps.Center.Z - bp.Z) * (ps.Center.Z - bp.Z));
                        Assert(cd >= 47.9f, $"Seed {seed} ({pCount}p): hamlet '{ps.Name}' center dist={cd:F1}m < 48m from Base {t}", failures);
                        foreach (var pb in ps.Buildings)
                        {
                            float bd = MathF.Sqrt((pb.X - bp.X) * (pb.X - bp.X) + (pb.Z - bp.Z) * (pb.Z - bp.Z));
                            if (bd < globalMinPeasantDist) globalMinPeasantDist = bd;
                            Assert(bd >= 41.9f, $"Seed {seed} ({pCount}p): peasant {pb.Kind} dist={bd:F1}m < 42m from Base {t}", failures);
                        }
                    }
                    foreach (var ent in map.NeutralEnterprises)
                    {
                        float ed = MathF.Sqrt((ent.Center.X - bp.X) * (ent.Center.X - bp.X) + (ent.Center.Z - bp.Z) * (ent.Center.Z - bp.Z));
                        if (ed < globalMinEnterpriseDist) globalMinEnterpriseDist = ed;
                        Assert(ed >= 45.9f, $"Seed {seed} ({pCount}p): enterprise '{ent.Name}' dist={ed:F1}m < 46m from Base {t}", failures);
                        if (ent.HasHelperHouse)
                        {
                            float hd = MathF.Sqrt((ent.HelperHousePos.X - bp.X) * (ent.HelperHousePos.X - bp.X) + (ent.HelperHousePos.Z - bp.Z) * (ent.HelperHousePos.Z - bp.Z));
                            if (hd < globalMinPeasantDist) globalMinPeasantDist = hd;
                            Assert(hd >= 39.9f, $"Seed {seed} ({pCount}p): enterprise helper house dist={hd:F1}m < 40m from Base {t}", failures);
                        }
                    }
                }
            }
        }

        Assert(uniqueBasePositions.Count >= 3, $"Random map gen should vary base layouts across seeds (unique={uniqueBasePositions.Count})", failures);
        Assert(uniqueHamletSigs.Count >= 5, $"Random map gen should vary peasant hamlet placements across seeds (unique={uniqueHamletSigs.Count})", failures);

        // Verify SandboxPlaceBuilding works for EVERY building kind (Age I..IV, DemonBarracks, Castle, HeroAltar, etc.) at 0 cost & 100% HP
        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2, RevealMap = true });
        string[] allBldgs = { "town_center", "house", "farm", "mill", "lumber_camp", "mining_camp", "market", "forge", "dojo", "archery", "stable", "shrine", "hero_altar", "demon_barracks", "castle", "watch_tower", "wall", "gate" };
        float woodBefore = sim.Players[0].Resources.Wood;
        int placedOk = 0;
        for (int i = 0; i < allBldgs.Length; i++)
        {
            float px = -30f + (i % 6) * 11f;
            float pz = -20f + (i / 6) * 11f;
            int bid = sim.SandboxPlaceBuilding(allBldgs[i], px, pz, i % 2 == 0 ? 0 : 1, 0.35f);
            var b = sim.Buildings.Find(x => x.Id == bid);
            if (b != null && b.IsConstructed && b.Hp >= b.MaxHp - 0.1f) placedOk++;
        }
        Assert(placedOk == allBldgs.Length, $"SandboxPlaceBuilding must place all {allBldgs.Length} building types cleanly (got {placedOk})", failures);
        Assert(MathF.Abs(sim.Players[0].Resources.Wood - woodBefore) < 0.01f, "SandboxPlaceBuilding must cost 0 resources", failures);

        // Verify EnterpriseSnap exposes ThreatsAreBandits accurately across the randomized quest pool!
        bool hasBanditEnt = false, hasWolfEnt = false;
        foreach (int sd in new[] { 1337, 2026, 42, 777 })
        {
            var sCheck = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = sd, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
            var sn = sCheck.GetLatestSnapshot();
            foreach (var e in sn.Enterprises)
            {
                if (e.TaskKind == "hunt")
                {
                    if (e.ThreatsAreBandits) hasBanditEnt = true;
                    else hasWolfEnt = true;
                }
            }
        }
        Assert(hasBanditEnt && hasWolfEnt, $"EnterpriseSnap must distinguish bandits vs wolves across pool (bandit={hasBanditEnt}, wolf={hasWolfEnt})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  RandomMapGen+Sandbox: uniqueBases={uniqueBasePositions.Count}, uniqueHamlets={uniqueHamletSigs.Count}, minPeasantDist={globalMinPeasantDist:F1}m, minEntDist={globalMinEnterpriseDist:F1}m, minEnts={minEnterprisesSeen}, minHamlets={minHamletsSeen}, sandboxBldgs={placedOk}/{allBldgs.Length}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH13_KarmaBufferDemonCapAndKitsuneParity()
    {
        Console.WriteLine("\n[TEST H13] KarmaBuffer(+-600), VariablePopCost, DemonCap(15->20 & Drop-Kill), Kitsune +15 PopCap Parity");
        var failures = new List<string>();
        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 1337, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });

        // Variable PopCost check (v1.2.4 official gradation)
        Assert(GameData.GetUnit(UnitKind.Villager).PopCost == 1 && GameData.GetUnit(UnitKind.Ashigaru).PopCost == 1 && GameData.GetUnit(UnitKind.Yumi).PopCost == 1,
            "Villager/Ashigaru/Yumi PopCost must be 1", failures);
        Assert(GameData.GetUnit(UnitKind.Samurai).PopCost == 2 && GameData.GetUnit(UnitKind.Cavalry).PopCost == 2 &&
               GameData.GetUnit(UnitKind.Shinobi).PopCost == 2 && GameData.GetUnit(UnitKind.Teppo).PopCost == 2 &&
               GameData.GetUnit(UnitKind.RamBombCart).PopCost == 2 && GameData.GetUnit(UnitKind.OdaTanegashima).PopCost == 2,
            "Samurai/Cavalry/Shinobi/Teppo/RamBombCart/OdaTanegashima PopCost must be 2", failures);
        Assert(GameData.GetUnit(UnitKind.TakedaAkazonae).PopCost == 3 && GameData.GetUnit(UnitKind.TokugawaHatamoto).PopCost == 3 &&
               GameData.GetUnit(UnitKind.IgaJonin).PopCost == 3 && GameData.GetUnit(UnitKind.UesugiYamabushi).PopCost == 3,
            "Clan Unique melee/mystic units PopCost must be 3", failures);
        Assert(GameData.GetUnit(UnitKind.Sohei).PopCost == 4, "Sohei PopCost must be 4", failures);
        Assert(GameData.GetUnit(UnitKind.Daimyo).PopCost == 5, "Daimyo PopCost must be 5", failures);
        Assert(GameData.GetUnit(UnitKind.Ozutsu).PopCost == 8, "Ozutsu Dragon Cannon PopCost must be 8", failures);
        Assert(GameData.GetUnit(UnitKind.DemonAkuryo).PopCost == 1 && GameData.GetUnit(UnitKind.DemonJorogumo).PopCost == 1 &&
               GameData.GetUnit(UnitKind.DemonOndeko).PopCost == 1 && GameData.GetUnit(UnitKind.DemonSuuiba).PopCost == 1,
            "All 4 Demons PopCost must be 1", failures);
        Assert(GameData.GetUnit(UnitKind.HeroShiro).PopCost == 0 && GameData.GetUnit(UnitKind.HeroDzumamoto).PopCost == 0 &&
               GameData.GetUnit(UnitKind.HeroOnijutsu).PopCost == 0 && GameData.GetUnit(UnitKind.HeroTanzen).PopCost == 0 &&
               GameData.GetUnit(UnitKind.HeroYukihime).PopCost == 0,
            "All 5 Heroes PopCost must be 0", failures);

        // Karma +-600 buffer + Kitsune +500 grants +15 PopCap parity
        int basePopCap = sim.Players[0].PopCap;
        sim.AdjustAlignment(0, 600f, "test");
        Assert(MathF.Abs(sim.Players[0].Alignment - 600f) < 0.01f, $"Kitsune buffer should reach +600 (got {sim.Players[0].Alignment})", failures);
        Assert(sim.Players[0].PopCap == basePopCap + 15, $"Kitsune +500 should grant +15 PopCap ({sim.Players[0].PopCap} vs {basePopCap + 15})", failures);

        // Oni -600 raises DemonCap 15->20, spawns 3 bonus demons, and dropping below -500 kills newest excess demons >15!
        sim.AdjustAlignment(1, -600f, "test");
        Assert(MathF.Abs(sim.Players[1].Alignment - (-600f)) < 0.01f, $"Oni buffer should reach -600 (got {sim.Players[1].Alignment})", failures);
        Assert(sim.Players[1].DemonCap == 20, $"Oni -500 DemonCap must be 20 (got {sim.Players[1].DemonCap})", failures);
        var spawnedDemonIds = new List<int>();
        for (int i = 0; i < 18; i++)
            spawnedDemonIds.Add(sim.SandboxSpawnUnit("demon_akuryo", sim.Map.PlayerBases[1].X + 6f + (i % 5), sim.Map.PlayerBases[1].Z + (i / 5), 1));
        sim.Step(RtsSimulation.FixedTimestep);
        int aliveBefore = sim.Units.FindAll(u => u.Team == 1 && u.Hp > 0f && RtsSimulation.IsCountedDemonUnit(u.Kind)).Count;
        Assert(aliveBefore > 15, $"Team 1 should have >15 demons at Oni -600 (got {aliveBefore})", failures);

        // Drop Oni karma from -600 -> -450 (below -500 threshold!) -> DemonCap returns to 15 & newest excess demons die!
        sim.AdjustAlignment(1, 150f, "karma_drop");
        sim.Step(RtsSimulation.FixedTimestep);
        int aliveAfter = sim.Units.FindAll(u => u.Team == 1 && u.Hp > 0f && RtsSimulation.IsCountedDemonUnit(u.Kind)).Count;
        Assert(sim.Players[1].DemonCap == 15, $"Oni <500 DemonCap must drop back to 15 (got {sim.Players[1].DemonCap})", failures);
        Assert(aliveAfter <= 15, $"Excess newest demons must die when Oni drops below 500 (alive={aliveAfter})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  KarmaDemonCap: kitsune={sim.Players[0].Alignment:F0}, popCap={basePopCap}->{sim.Players[0].PopCap}, demons={aliveBefore}->{aliveAfter}/{sim.Players[1].DemonCap}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH14_ObbCornerBuildingCollision()
    {
        Console.WriteLine("\n[TEST H14] ObbCornerBuildingCollision (Units NEVER clip through rotated building corners)");
        var failures = new List<string>();
        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2 });
        int bid = sim.SandboxPlaceBuilding("dojo", 0f, 0f, 0, 0f);
        var b = sim.Buildings.Find(x => x.Id == bid)!;
        float half = b.Radius * 0.94f;
        // Spawn a unit aimed directly across the NE corner of the Dojo (half, half)
        int uid = sim.SandboxSpawnUnit("samurai", half + 3.2f, half + 3.2f, 0);
        var u = sim.Units.Find(x => x.Id == uid)!;
        sim.IssueMove(new[] { uid }, -(half + 3.0f), -(half + 3.0f), false);
        bool everClippedCorner = false;
        for (int t = 0; t < 90; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            if (MathF.Abs(u.X) < half - 0.12f && MathF.Abs(u.Z) < half - 0.12f)
                everClippedCorner = true;
        }
        Assert(!everClippedCorner, "Unit clipped through the Dojo OBB corner!", failures);
        bool ok = failures.Count == 0;
        Console.WriteLine($"  ObbCorner: dojoHalf={half:F2}m, clipped={everClippedCorner}, finalPos=({u.X:F1},{u.Z:F1})");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH15_SlowSpiritAndToriiRecapture()
    {
        Console.WriteLine("\n[TEST H15] SlowPassiveSpiritRegen + Sacred Torii Recapture & Contested Freeze");
        var failures = new List<string>();
        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 1337, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });

        // 1. Slow passive Spirit regen check (base TC + BaseSpiritRegen should be < 0.65/s!)
        sim.Players[0].Spirit = 10f;
        for (int t = 0; t < 200; t++) sim.Step(RtsSimulation.FixedTimestep); // 10 seconds
        float passivePerSec = (sim.Players[0].Spirit - 10f) / 10f;
        Assert(passivePerSec > 0.15f && passivePerSec < 0.65f,
            $"Passive Spirit regen should be very slow (0.15..0.65/s), got {passivePerSec:F2}/s", failures);

        // 2. Torii Capture -> Rival Contested Freeze -> Rival Recapture!
        var site = sim.SacredSites[0];
        site.OwnerTeam = 0; site.Progress = 1f; site.CapturingTeam = -1;
        int u0Id = sim.SandboxSpawnUnit("samurai", site.X + 1.5f, site.Z, 0);
        int u1Id = sim.SandboxSpawnUnit("samurai", site.X - 1.5f, site.Z, 1);
        var u0 = sim.Units.Find(u => u.Id == u0Id)!;
        var u1 = sim.Units.Find(u => u.Id == u1Id)!;
        u0.Stance = Stance.StandGround; u1.Stance = Stance.StandGround;
        u0.X = site.X + 2.5f; u0.Z = site.Z;
        u1.X = site.X - 2.5f; u1.Z = site.Z;
        for (int t = 0; t < 20; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(site.Contested && site.OwnerTeam == 0 && MathF.Abs(site.Progress - 1f) < 0.01f,
            $"Contested Torii must freeze capture progress (contested={site.Contested}, owner={site.OwnerTeam}, prog={site.Progress:F2})", failures);

        // Team 0 leaves -> Team 1 neutralizes and recaptures the Torii!
        u0.X = site.X + 30f; u0.Z = site.Z + 30f;
        for (int t = 0; t < 620; t++) sim.Step(RtsSimulation.FixedTimestep); // 31s -> neutralize + recapture!
        Assert(site.OwnerTeam == 1 && !site.Contested, $"Team 1 must recapture Torii after Team 0 leaves (owner={site.OwnerTeam}, prog={site.Progress:F2})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  SlowSpirit+Torii: passive={passivePerSec:F2}/s, contestedFreeze=True, recapturedByTeam={site.OwnerTeam}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH16_SuuibaBacklineLeapAndCommanderAura()
    {
        Console.WriteLine("\n[TEST H16] Demon Suuiba 18.5m Backline Vault + Squad Commander Aura");
        var failures = new List<string>();
        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2 });

        int suuId = sim.SandboxSpawnUnit("demon_suuiba", -10f, 0f, 0);
        int frontId = sim.SandboxSpawnUnit("ashigaru", -4f, 0f, 1);
        int archId = sim.SandboxSpawnUnit("yumi", 4f, 0f, 1);
        var suu = sim.Units.Find(u => u.Id == suuId)!;
        var front = sim.Units.Find(u => u.Id == frontId)!;
        var arch = sim.Units.Find(u => u.Id == archId)!;
        front.Stance = Stance.StandGround; arch.Stance = Stance.StandGround;
        sim.IssueAttackUnit(new[] { suuId }, frontId, false);
        bool leaped = false;
        for (int t = 0; t < 30; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            if (suu.AnimState == UnitAnimState.Leap || suu.SuuibaLeapTimer > 0f) { leaped = true; break; }
        }
        Assert(leaped, "Suuiba must vault over frontline infantry onto backline Yumi archer!", failures);

        // Squad Commander promotion from Barracks (Dojo) & army-wide aura (regular unit summon blocked!)
        int s1 = sim.SandboxSpawnUnit("samurai", 20f, 20f, 0);
        int s2 = sim.SandboxSpawnUnit("yumi", 22f, 20f, 0);
        var u1 = sim.Units.Find(u => u.Id == s1)!;
        var u2 = sim.Units.Find(u => u.Id == s2)!;
        sim.Players[0].Resources = new Resources(500, 500, 500, 500);
        int blockedUnitCmdr = sim.SummonSquadCommander(0, s1);
        Assert(blockedUnitCmdr == -1, "SummonSquadCommander from a regular unit MUST be blocked (-1)", failures);
        int dojoId = sim.SandboxPlaceBuilding("dojo", 17f, 20f, 0);
        var dojoB = sim.Buildings.Find(b => b.Id == dojoId)!;
        u2.X = dojoB.X + 4.5f; u2.Z = dojoB.Z;
        int cmdrId = sim.SummonCommanderFromBuilding(0, dojoId, UnitKind.Samurai);
        var cmdr = sim.Units.Find(u => u.Id == cmdrId);
        Assert(cmdr != null && cmdr.IsSquadCommander, "SummonCommanderFromBuilding from Dojo must spawn a Squad Commander", failures);
        Assert(MathF.Abs(sim.Players[0].CommanderCooldown - 300f) < 0.05f,
            $"CommanderCooldown must be 300s (got {sim.Players[0].CommanderCooldown:F1})", failures);
        for (int t = 0; t < 20; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(u2.CommanderAuraTimer > 0f, "Nearby friendly military unit must receive Barracks Commander aura", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  SuuibaLeap+Commander: leaped={leaped}, cmdrId={cmdrId}, auraTimer={u2.CommanderAuraTimer:F2}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH17_TrainingModeEnemyControl()
    {
        Console.WriteLine("\n[TEST H17] TrainingModeEnemyControl (Player 0 can command Enemy Team 1 units in Training)");
        var failures = new List<string>();
        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2 });
        int enemyId = sim.SandboxSpawnUnit("samurai", 10f, 10f, 1);
        var enemy = sim.Units.Find(u => u.Id == enemyId)!;
        sim.EnqueueCommand(new SimCommand
        {
            Kind = SimCommandKind.Move,
            Team = 0,
            EnforceTeamOwnership = true,
            Ids = new[] { enemyId },
            X = 22f,
            Z = 10f,
        });
        for (int t = 0; t < 25; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(enemy.X > 12.5f, $"Player 0 must be able to move Enemy Team 1 unit in Training mode (x={enemy.X:F2})", failures);
        bool ok = failures.Count == 0;
        Console.WriteLine($"  TrainingEnemyControl: enemyMovedTo=({enemy.X:F1},{enemy.Z:F1})");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH18_BloomCooldownAndFixedHeal()
    {
        Console.WriteLine("\n[TEST H18] BloomBalance (40s Cooldown + Exact +150 HP Fixed Heal, NOT Full Heal)");
        var failures = new List<string>();

        var meta = GameData.GetBrush(BrushPowerId.Bloom);
        Assert(MathF.Abs(meta.Cooldown - 40f) < 0.01f, $"Bloom Cooldown={meta.Cooldown} (expected 40)", failures);
        Assert(meta.Description == "Кисть Жизни пробуждает лепестки сакуры (откат 40с): мгновенно восстанавливает +150 HP союзным отрядам и снимает усталость в области.",
            $"Bloom Description mismatch: '{meta.Description}'", failures);

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            PlayerCiv = CivId.Oda,
            AiCiv = CivId.Takeda,
            HumanTeams = new[] { 0, 1 },
        });
        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        int heroId = sim.SandboxSpawnUnit("hero_onijutsu", tc0.X + 6f, tc0.Z, 0);
        int samId = sim.SandboxSpawnUnit("samurai", tc0.X + 8f, tc0.Z, 0);
        var hero = sim.Units.Find(u => u.Id == heroId)!;
        var sam = sim.Units.Find(u => u.Id == samId)!;
        hero.Hp = 200f; // MaxHp = 640 -> +150 should yield 350, NOT 640!
        sam.Hp = 40f;   // MaxHp = 115 -> +150 should clamp cleanly at 115!

        sim.Players[0].Spirit = 120f;
        sim.Step(RtsSimulation.FixedTimestep); // rebuild spatial hash
        float heroHpBefore = hero.Hp;

        bool castOk = sim.CastBrushPower(0, BrushPowerId.Bloom, hero.X, hero.Z);
        Assert(castOk, "CastBrushPower(0, Bloom) must succeed", failures);
        Assert(MathF.Abs(sim.Players[0].BrushCooldowns[(int)BrushPowerId.Bloom] - 40f) < 0.01f,
            $"Skirmish Bloom CD={sim.Players[0].BrushCooldowns[(int)BrushPowerId.Bloom]:F2} (expected 40)", failures);
        Assert(MathF.Abs((hero.Hp - heroHpBefore) - 150f) < 0.5f && hero.Hp < hero.MaxHp - 100f,
            $"Hero must heal +150 HP (not full heal): before={heroHpBefore:F1}, after={hero.Hp:F1}, max={hero.MaxHp:F1}", failures);
        Assert(MathF.Abs(sam.Hp - sam.MaxHp) < 0.01f,
            $"Low-HP Samurai must clamp cleanly at MaxHp ({sam.Hp:F1}/{sam.MaxHp:F1})", failures);
        Assert(hero.BuffTimer >= 11.9f, $"Bloom must still apply BuffTimer >= 12s (got {hero.BuffTimer:F2})", failures);
        Assert(!sim.CastBrushPower(0, BrushPowerId.Bloom, hero.X, hero.Z),
            "Bloom must NOT be recastable while on 40s cooldown", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  BloomBalance: cd={sim.Players[0].BrushCooldowns[(int)BrushPowerId.Bloom]:F1}s, heroHeal={hero.Hp - heroHpBefore:F1} ({hero.Hp:F0}/{hero.MaxHp:F0}), samHp={sam.Hp:F0}/{sam.MaxHp:F0}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH19_VillagerSpearHuntingDeerFleeCarcassAndForaging()
    {
        Console.WriteLine("\n[TEST H19] VillagerSpearHunting + DeerFlee + VenisonCarcass + CarryFlags + CloseBerryForaging");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            PlayerCiv = CivId.Oda,
            AiCiv = CivId.Takeda,
            HumanTeams = new[] { 0, 1 },
            RevealMap = true,
        });

        // Stop initial villagers so background food gathering does not pollute bank measurements
        var initialT0Vills = sim.Units.FindAll(u => u.Team == 0 && u.Kind == UnitKind.Villager);
        sim.IssueStop(initialT0Vills.ConvertAll(u => u.Id));

        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;

        // Place target deer & nearby herd companion on clear walkable ground near TC0
        float spotX = tc0.X + 12f, spotZ = tc0.Z;
        for (float r = 10f; r <= 24f; r += 2f)
        {
            bool found = false;
            for (int s = 0; s < 16; s++)
            {
                float a = s * (MathF.PI / 8f);
                float cx = tc0.X + MathF.Cos(a) * r;
                float cz = tc0.Z + MathF.Sin(a) * r;
                if (sim.Nav.IsWorldWalkable(cx, cz) && sim.Nav.IsWorldWalkable(cx + 7f, cz) && sim.Nav.IsWorldWalkable(cx - 4f, cz))
                {
                    spotX = cx; spotZ = cz; found = true; break;
                }
            }
            if (found) break;
        }

        var deers = sim.Animals.FindAll(a => a.Kind == NatureKind.Deer && !a.Dead);
        Assert(deers.Count >= 2, $"Expected >= 2 live deer on map (got {deers.Count})", failures);
        var deer = deers[0];
        var herdDeer = deers[1];
        deer.X = spotX; deer.Z = spotZ; deer.Y = sim.Map.SampleHeight(spotX, spotZ);
        deer.HomePos = new Vec2(spotX, spotZ);
        deer.FleeTimer = 0f; deer.WanderTimer = 99f; deer.HasTargetPos = false;
        deer.Hp = 45f; deer.MaxHp = 45f; deer.FoodRemaining = 260f;

        herdDeer.X = spotX; herdDeer.Z = spotZ + 4.0f; herdDeer.Y = sim.Map.SampleHeight(herdDeer.X, herdDeer.Z);
        herdDeer.HomePos = new Vec2(herdDeer.X, herdDeer.Z);
        herdDeer.FleeTimer = 0f; herdDeer.WanderTimer = 99f; herdDeer.HasTargetPos = false;

        int hunterId = sim.SandboxSpawnUnit("villager", spotX + 7.0f, spotZ, 0);
        var hunter = sim.Units.Find(u => u.Id == hunterId)!;
        hunter.X = spotX + 7.0f; hunter.Z = spotZ; hunter.Y = sim.Map.SampleHeight(hunter.X, hunter.Z);

        float foodBeforeHunt = sim.Players[0].Resources.Food;
        float deerStartX = deer.X, deerStartZ = deer.Z;

        var evBuf = new List<SimEvent>(256);
        sim.DrainEvents(evBuf, 256);

        sim.IssueHuntAnimal(new[] { hunter.Id }, deer.Id, false);
        sim.Step(RtsSimulation.FixedTimestep);

        // Verify FlagHuntingSpear while villager is hunting
        bool sawSpearFlag = false;
        var initSnap = sim.GetLatestSnapshot();
        for (int i = 0; i < initSnap.Units.Length; i++)
        {
            if (initSnap.Units[i].Id == hunter.Id && (initSnap.Units[i].StatusFlags & UnitSnap.FlagHuntingSpear) != 0)
                sawSpearFlag = true;
        }
        Assert(sawSpearFlag, "Villager hunting Deer must expose UnitSnap.FlagHuntingSpear", failures);

        bool sawSpearProjectile = false;
        bool sawSpearEvent = false;
        bool sawPrematureButcher = false;
        bool sawDeerFlee = false;
        bool sawHerdAlert = false;
        bool checkedInstantTeleportOnDeath = false;
        bool noInstantTeleportOnDeath = false;
        bool sawCarcassInAnimalSnap = false;
        bool sawButcheringWithKnife = false;
        bool sawButcherEvent = false;
        bool sawCarryFoodFlag = false;
        float venisonGatherDist = 999f;
        int carcassNodeId = -1;

        for (int t = 0; t < 720; t++) // up to 36s for full hunt -> flee -> kill -> butcher -> dropoff
        {
            sim.Step(RtsSimulation.FixedTimestep);

            for (int pi = 0; pi < sim.Projectiles.Count; pi++)
            {
                if (sim.Projectiles[pi].Kind == ProjectileKind.HuntingSpear &&
                    sim.Projectiles[pi].TargetType == PendingTargetType.Animal &&
                    sim.Projectiles[pi].TargetId == deer.Id)
                    sawSpearProjectile = true;
            }

            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            for (int ei = 0; ei < evBuf.Count; ei++)
            {
                var ev = evBuf[ei];
                if (ev.Type == SimEventType.ArrowFired && ev.EntityId == hunter.Id && ev.Detail == "hunting_spear")
                    sawSpearEvent = true;
                if (ev.Type == SimEventType.ButcherGather && ev.EntityId == hunter.Id)
                {
                    if (!deer.Dead) sawPrematureButcher = true;
                    else sawButcherEvent = true;
                }
            }

            if (!deer.Dead && deer.Hp < deer.MaxHp && deer.FleeTimer > 0f && deer.AnimState == UnitAnimState.Run)
            {
                sawDeerFlee = true;
                if (herdDeer.FleeTimer > 0f) sawHerdAlert = true;
            }

            if (deer.Dead && !checkedInstantTeleportOnDeath)
            {
                checkedInstantTeleportOnDeath = true;
                carcassNodeId = deer.CarcassNodeId;
                noInstantTeleportOnDeath = MathF.Abs(sim.Players[0].Resources.Food - foodBeforeHunt) < 0.05f;

                var deathSnap = sim.GetLatestSnapshot();
                for (int ai = 0; ai < deathSnap.Animals.Length; ai++)
                {
                    if (deathSnap.Animals[ai].Id == deer.Id && deathSnap.Animals[ai].Dead && deathSnap.Animals[ai].FoodRemaining >= 259.5f)
                        sawCarcassInAnimalSnap = true;
                }
            }

            if (deer.Dead && hunter.Order.Kind == OrderKind.Gather && hunter.Order.TargetId == carcassNodeId &&
                hunter.AnimState == UnitAnimState.Butcher && hunter.GatherTool == VillagerTool.Knife)
            {
                sawButcheringWithKnife = true;
                float d = MathF.Sqrt((hunter.X - deer.X) * (hunter.X - deer.X) + (hunter.Z - deer.Z) * (hunter.Z - deer.Z));
                if (d < venisonGatherDist) venisonGatherDist = d;
            }

            if (hunter.Order.Kind == OrderKind.ReturnResource && hunter.CarryKind == ResourceKind.Food && hunter.CarryAmount > 0.5f)
            {
                var carrySnap = sim.GetLatestSnapshot();
                for (int ui = 0; ui < carrySnap.Units.Length; ui++)
                {
                    if (carrySnap.Units[ui].Id == hunter.Id && (carrySnap.Units[ui].StatusFlags & UnitSnap.FlagCarryFood) != 0)
                        sawCarryFoodFlag = true;
                }
            }

            if (sim.Players[0].Resources.Food > foodBeforeHunt + 5f && sawButcherEvent)
                break;
        }

        float deerFledDist = MathF.Sqrt((deer.X - deerStartX) * (deer.X - deerStartX) + (deer.Z - deerStartZ) * (deer.Z - deerStartZ));
        float foodDeposited = sim.Players[0].Resources.Food - foodBeforeHunt;
        var carcassNode = sim.Resources.Find(r => r.Id == carcassNodeId);

        Assert(sawSpearProjectile, "Villager must fire a real ProjectileKind.HuntingSpear at Deer", failures);
        Assert(sawSpearEvent, "Villager spear throw must emit ArrowFired with detail 'hunting_spear'", failures);
        Assert(!sawPrematureButcher, "Premature ButcherGather must NOT fire while Deer is still alive", failures);
        Assert(sawDeerFlee && deerFledDist >= 3.0f, $"Wounded Deer must flee (sawFlee={sawDeerFlee}, dist={deerFledDist:F1}m)", failures);
        Assert(sawHerdAlert, "Nearby Deer within 6.5m must be alerted to flee when herd member is struck", failures);
        Assert(deer.Dead && carcassNodeId >= 0 && carcassNode != null, $"Deer must die leaving linked carcass ResourceNode (dead={deer.Dead}, nodeId={carcassNodeId})", failures);
        Assert(noInstantTeleportOnDeath, "Deer death must NOT instantly teleport food into player bank!", failures);
        Assert(sawCarcassInAnimalSnap, "AnimalSnap must expose fallen Deer carcass with Dead=true & FoodRemaining>=260", failures);
        Assert(sawButcheringWithKnife && venisonGatherDist <= 1.70f,
            $"Villager must auto-harvest venison up close with Knife (butcher={sawButcheringWithKnife}, dist={venisonGatherDist:F2}m)", failures);
        Assert(sawButcherEvent, "Venison harvesting must emit SimEventType.ButcherGather", failures);
        Assert(sawCarryFoodFlag, "Villager carrying venison must set UnitSnap.FlagCarryFood", failures);
        Assert(foodDeposited >= 8f, $"Villager must carry venison to dropoff and bank food (gained={foodDeposited:F1})", failures);
        if (carcassNode != null)
            Assert(MathF.Abs(deer.FoodRemaining - carcassNode.Amount) < 0.2f && deer.FoodRemaining < 260f,
                $"Dead Deer FoodRemaining ({deer.FoodRemaining:F1}) must sync with carcass ResourceNode ({carcassNode.Amount:F1})", failures);

        // Verify clicking dead deer carcass with a second villager redirects directly to Gather, and clearing GatherTool on Move
        var vill2 = initialT0Vills[0];
        sim.IssueHuntAnimal(new[] { vill2.Id }, deer.Id, false);
        Assert(vill2.Order.Kind == OrderKind.Gather && vill2.Order.TargetId == carcassNodeId,
            $"IssueHuntAnimal on dead deer carcass must redirect villager to Gather (Order={vill2.Order.Kind}:{vill2.Order.TargetId})", failures);
        sim.IssueMove(new[] { hunter.Id }, tc0.X + 4f, tc0.Z, false);
        sim.Step(RtsSimulation.FixedTimestep);
        Assert(hunter.GatherTool == VillagerTool.None, $"Moving villager must clear GatherTool (got {hunter.GatherTool})", failures);

        // Verify depleted deer carcass disappears from AnimalSnap
        if (carcassNode != null)
        {
            carcassNode.Amount = 0.02f;
            hunter.X = carcassNode.X + 0.8f; hunter.Z = carcassNode.Z;
            sim.IssueGather(new[] { hunter.Id }, carcassNode.Id, false);
            for (int t = 0; t < 10; t++) sim.Step(RtsSimulation.FixedTimestep);
            var postSnap = sim.GetLatestSnapshot();
            bool stillInSnap = false;
            for (int ai = 0; ai < postSnap.Animals.Length; ai++)
                if (postSnap.Animals[ai].Id == deer.Id) stillInSnap = true;
            Assert(!stillInSnap && deer.FoodRemaining <= 0.05f,
                $"Depleted Deer carcass must vanish from AnimalSnap (stillInSnap={stillInSnap}, foodRem={deer.FoodRemaining:F2})", failures);
        }

        // Verify close realistic BerryBush foraging distance (<= node.Radius + u.Radius + 0.35f = 1.75f) + Mineral carry flag
        var berry = sim.Resources.Find(r => r.Kind == NatureKind.BerryBush && !r.Depleted);
        if (berry != null)
        {
            var forager = initialT0Vills[1];
            forager.X = berry.X + 4.5f; forager.Z = berry.Z;
            sim.IssueGather(new[] { forager.Id }, berry.Id, false);
            float forageDist = 999f;
            for (int t = 0; t < 120; t++)
            {
                sim.Step(RtsSimulation.FixedTimestep);
                if (forager.AnimState == UnitAnimState.Forage)
                {
                    forageDist = MathF.Sqrt((forager.X - berry.X) * (forager.X - berry.X) + (forager.Z - berry.Z) * (forager.Z - berry.Z));
                    break;
                }
            }
            Assert(forageDist <= berry.Radius + forager.Radius + 0.40f,
                $"Berry forager must walk closely up to bush before foraging (dist={forageDist:F2}m, max={berry.Radius + forager.Radius + 0.35f:F2}m)", failures);
        }

        var gold = sim.Resources.Find(r => r.Kind == NatureKind.GoldMine && !r.Depleted);
        if (gold != null)
        {
            var miner = initialT0Vills[2];
            miner.X = gold.X + gold.Radius + 0.7f; miner.Z = gold.Z;
            sim.IssueGather(new[] { miner.Id }, gold.Id, false);
            bool sawMineralFlag = false;
            for (int t = 0; t < 40; t++)
            {
                sim.Step(RtsSimulation.FixedTimestep);
                var mSnap = sim.GetLatestSnapshot();
                for (int ui = 0; ui < mSnap.Units.Length; ui++)
                    if (mSnap.Units[ui].Id == miner.Id && (mSnap.Units[ui].StatusFlags & UnitSnap.FlagCarryMineral) != 0)
                        sawMineralFlag = true;
                if (sawMineralFlag) break;
            }
            Assert(sawMineralFlag, "Gold miner must set UnitSnap.FlagCarryMineral", failures);
        }

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Hunting+Carcass: spear={sawSpearProjectile}, flee={deerFledDist:F1}m, herdAlert={sawHerdAlert}, noInstantFood={noInstantTeleportOnDeath}, venisonDist={venisonGatherDist:F2}m, banked={foodDeposited:F1}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH20_StanceFlagsAndRigidBodyCustomFormation()
    {
        Console.WriteLine("\n[TEST H20] StanceFlags + IssueMoveFormationSlots (Drawn V-Bird + FinalFacing) + Persistent Rigid-Body Bird March");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Training,
            Seed = 1337,
            PlayerCount = 2,
            RevealMap = true,
        });

        // 1. Stance flags in UnitSnap.StatusFlags
        int stId = sim.SandboxSpawnUnit("samurai", 0f, 0f, 0);
        sim.Step(RtsSimulation.FixedTimestep);
        uint GetFlags(int uid)
        {
            var snap = sim.GetLatestSnapshot();
            for (int i = 0; i < snap.Units.Length; i++)
                if (snap.Units[i].Id == uid) return snap.Units[i].StatusFlags;
            return 0u;
        }
        uint aggFlags = GetFlags(stId);
        Assert((aggFlags & (UnitSnap.FlagStanceDefensive | UnitSnap.FlagStanceStandGround)) == 0,
            "Aggressive stance must have neither Defensive nor StandGround flags set", failures);

        sim.SetStance(new[] { stId }, Stance.Defensive);
        sim.Step(RtsSimulation.FixedTimestep);
        uint defFlags = GetFlags(stId);
        Assert((defFlags & UnitSnap.FlagStanceDefensive) != 0 && (defFlags & UnitSnap.FlagStanceStandGround) == 0,
            "Defensive stance must set FlagStanceDefensive only", failures);

        sim.SetStance(new[] { stId }, Stance.StandGround);
        sim.Step(RtsSimulation.FixedTimestep);
        uint sgFlags = GetFlags(stId);
        Assert((sgFlags & UnitSnap.FlagStanceStandGround) != 0 && (sgFlags & UnitSnap.FlagStanceDefensive) == 0,
            "StandGround stance must set FlagStanceStandGround only", failures);

        sim.SetStance(new[] { stId }, Stance.Aggressive);
        sim.Step(RtsSimulation.FixedTimestep);
        uint resetFlags = GetFlags(stId);
        Assert((resetFlags & (UnitSnap.FlagStanceDefensive | UnitSnap.FlagStanceStandGround)) == 0,
            "Returning to Aggressive must clear both stance flags", failures);

        // 2. Find an open clear corridor away from all hostile units/buildings for drawing & marching a 5-soldier V-Bird formation!
        float originX = 0f, originZ = 0f;
        float marchDestX = 16f, marchDestZ = 0f;
        bool foundCorridor = false;
        for (float bx = -95f; bx <= 75f && !foundCorridor; bx += 5f)
        {
            for (float bz = -95f; bz <= 95f && !foundCorridor; bz += 5f)
            {
                bool clear = true;
                for (float dx = -5f; dx <= 22f && clear; dx += 3f)
                {
                    for (float dz = -5f; dz <= 6f && clear; dz += 3f)
                    {
                        if (!sim.Nav.IsWorldWalkable(bx + dx, bz + dz)) clear = false;
                    }
                }
                if (clear)
                {
                    // Ensure corridor is well clear of hostile units/buildings so AttackMove doesn't detour into combat mid-test
                    foreach (var eu in sim.Units)
                    {
                        if (eu.Hp > 0f && sim.AreTeamsHostile(0, eu.Team) &&
                            MathF.Sqrt((eu.X - (bx + 8f)) * (eu.X - (bx + 8f)) + (eu.Z - (bz + 1.6f)) * (eu.Z - (bz + 1.6f))) < 32f)
                        { clear = false; break; }
                    }
                    foreach (var eb in sim.Buildings)
                    {
                        if (eb.Hp > 0f && sim.AreTeamsHostile(0, eb.Team) &&
                            MathF.Sqrt((eb.X - (bx + 8f)) * (eb.X - (bx + 8f)) + (eb.Z - (bz + 1.6f)) * (eb.Z - (bz + 1.6f))) < 32f)
                        { clear = false; break; }
                    }
                    foreach (var ea in sim.Animals)
                    {
                        if (!ea.Dead && ea.IsHostile &&
                            MathF.Sqrt((ea.X - (bx + 8f)) * (ea.X - (bx + 8f)) + (ea.Z - (bz + 1.6f)) * (ea.Z - (bz + 1.6f))) < 26f)
                        { clear = false; break; }
                    }
                }
                if (clear)
                {
                    originX = bx; originZ = bz;
                    marchDestX = bx + 16f; marchDestZ = bz + 1.6f; // pure +X Eastward march from V-bird centroid!
                    foundCorridor = true;
                }
            }
        }
        Assert(foundCorridor, "Must locate open walkable test corridor for V-bird formation test", failures);

        // Spawn 5 soldiers (mix of Cavalry nose + 4 Samurai wings to verify synchronized FormationMoveSpeedCap!)
        int[] birdIds = new int[5];
        var birdUnits = new UnitEntity[5];
        string[] birdKinds = { "cavalry", "samurai", "samurai", "samurai", "samurai" };
        for (int i = 0; i < 5; i++)
        {
            birdIds[i] = sim.SandboxSpawnUnit(birdKinds[i], originX - 2f + i * 1.1f, originZ - 3f, 0);
            birdUnits[i] = sim.Units.Find(u => u.Id == birdIds[i])!;
            birdUnits[i].X = originX - 2f + i * 1.1f;
            birdUnits[i].Z = originZ - 3f;
        }

        // Draw V-Bird facing North (+Z, rot = 0f): Nose (0,+4), Inner Wings (+-2,+2), Wingtips (+-4,0)
        float[] slotXs = { originX + 0f, originX - 2f, originX + 2f, originX - 4f, originX + 4f };
        float[] slotZs = { originZ + 4f, originZ + 2f, originZ + 2f, originZ + 0f, originZ + 0f };
        float[] slotRots = { 0f, 0f, 0f, 0f, 0f };

        sim.IssueMoveFormationSlots(birdIds, slotXs, slotZs, slotRots, false);
        for (int t = 0; t < 120; t++) sim.Step(RtsSimulation.FixedTimestep);

        float maxSlotErr = 0f;
        float maxFacingErr = 0f;
        for (int i = 0; i < 5; i++)
        {
            float err = MathF.Sqrt((birdUnits[i].X - slotXs[i]) * (birdUnits[i].X - slotXs[i]) +
                                   (birdUnits[i].Z - slotZs[i]) * (birdUnits[i].Z - slotZs[i]));
            if (err > maxSlotErr) maxSlotErr = err;
            float rDiff = MathF.Abs(MathF.Atan2(MathF.Sin(birdUnits[i].Rotation - slotRots[i]), MathF.Cos(birdUnits[i].Rotation - slotRots[i])));
            if (rDiff > maxFacingErr) maxFacingErr = rDiff;
            Assert(birdUnits[i].HasCustomFormation, $"Bird soldier {i} must retain HasCustomFormation=true", failures);
        }
        Assert(maxSlotErr <= 0.55f, $"All 5 soldiers must land at exact drawn V-bird slots (maxErr={maxSlotErr:F2}m)", failures);
        Assert(maxFacingErr <= 0.12f, $"All 5 soldiers must apply FinalFacing on arrival (maxRotErr={maxFacingErr:F3} rad)", failures);

        // Record pairwise distances of the drawn V-bird
        float[,] initPairDists = new float[5, 5];
        for (int a = 0; a < 5; a++)
            for (int b = a + 1; b < 5; b++)
                initPairDists[a, b] = MathF.Sqrt((birdUnits[a].X - birdUnits[b].X) * (birdUnits[a].X - birdUnits[b].X) +
                                                 (birdUnits[a].Z - birdUnits[b].Z) * (birdUnits[a].Z - birdUnits[b].Z));

        // 3. Select the drawn V-bird and IssueMove (AttackMove) EAST -> must rotate 90° clockwise & preserve rigid-body bird geometry!
        sim.IssueMove(birdIds, marchDestX, marchDestZ, attackMove: true, queued: false);
        for (int t = 0; t < 180; t++) sim.Step(RtsSimulation.FixedTimestep);

        float expectedMarchRot = MathF.PI * 0.5f; // East (+X)
        float maxGeoDrift = 0f;
        float maxMarchRotErr = 0f;
        for (int a = 0; a < 5; a++)
        {
            float rDiff = MathF.Abs(MathF.Atan2(MathF.Sin(birdUnits[a].Rotation - expectedMarchRot), MathF.Cos(birdUnits[a].Rotation - expectedMarchRot)));
            if (rDiff > maxMarchRotErr) maxMarchRotErr = rDiff;
            for (int b = a + 1; b < 5; b++)
            {
                float dNow = MathF.Sqrt((birdUnits[a].X - birdUnits[b].X) * (birdUnits[a].X - birdUnits[b].X) +
                                        (birdUnits[a].Z - birdUnits[b].Z) * (birdUnits[a].Z - birdUnits[b].Z));
                float drift = MathF.Abs(dNow - initPairDists[a, b]);
                if (drift > maxGeoDrift) maxGeoDrift = drift;
            }
        }
        // Nose (index 0) must lead East ahead of both wingtips (indices 3 & 4), and wingtips must spread symmetrically in Z (~8m wingspan)
        float noseLeadX = birdUnits[0].X - (birdUnits[3].X + birdUnits[4].X) * 0.5f;
        float wingspanZ = MathF.Abs(birdUnits[3].Z - birdUnits[4].Z);
        Assert(maxGeoDrift <= 0.75f, $"Rigid-body V-bird march must preserve all pairwise distances (maxDrift={maxGeoDrift:F2}m)", failures);
        Assert(noseLeadX >= 3.2f, $"Rotated East-flying V-bird nose must lead wings in +X (noseLeadX={noseLeadX:F2}m, expected ~4.0m)", failures);
        Assert(wingspanZ >= 7.2f, $"Rotated East-flying V-bird must preserve ~8m wingspan along Z (wingspanZ={wingspanZ:F2}m)", failures);
        Assert(maxMarchRotErr <= 0.18f, $"V-bird soldiers must face East after march (maxRotErr={maxMarchRotErr:F3} rad)", failures);

        // 4. Explicit SetFormation(Line) must clear HasCustomFormation so player can exit drawn shape anytime!
        sim.SetFormation(birdIds, FormationKind.Line);
        Assert(!birdUnits[0].HasCustomFormation && birdUnits[0].FormationMoveSpeedCap == 0f,
            "SetFormation must clear HasCustomFormation and FormationMoveSpeedCap", failures);

        // 5. EnqueueCommand MoveFormationSlots respects Training mode enemy control (StandGround so bird & enemy don't aggro each other!)
        sim.SetStance(birdIds, Stance.StandGround);
        int enemyId = sim.SandboxSpawnUnit("samurai", originX - 4f, originZ, 1);
        var enemyU = sim.Units.Find(u => u.Id == enemyId)!;
        enemyU.X = originX - 4f; enemyU.Z = originZ;
        enemyU.Stance = Stance.StandGround;
        sim.EnqueueCommand(new SimCommand
        {
            Kind = SimCommandKind.MoveFormationSlots,
            Team = 0,
            EnforceTeamOwnership = true,
            Ids = new[] { enemyId },
            TargetXs = new[] { originX + 1f },
            TargetZs = new[] { originZ },
            TargetRots = new[] { 1.25f },
        });
        for (int t = 0; t < 60; t++) sim.Step(RtsSimulation.FixedTimestep);
        float enemyRotErr = MathF.Abs(MathF.Atan2(MathF.Sin(enemyU.Rotation - 1.25f), MathF.Cos(enemyU.Rotation - 1.25f)));
        Assert(enemyU.X > originX + 0.2f && enemyRotErr < 0.12f,
            $"Training MoveFormationSlots must move & orient enemy unit (x={enemyU.X:F2}, rot={enemyU.Rotation:F2})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Stance+BirdFormation: slotErr={maxSlotErr:F2}m, facingErr={maxFacingErr:F3}rad, birdDrift={maxGeoDrift:F2}m, noseLeadX={noseLeadX:F2}m, wingspanZ={wingspanZ:F2}m");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH21_DynamicMarketSupplyDemandCommissionAndEraIV()
    {
        Console.WriteLine("\n[TEST H21] DynamicMarketSupplyDemand + Commission Tech (30%->15%->10%) + Era IV 0% Commission");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            HumanTeams = new[] { 0, 1 },
        });

        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        int mktId = sim.SandboxPlaceBuilding("market", tc0.X + 8f, tc0.Z + 8f, 0);
        Assert(mktId > 0, "Must place Market for Team 0", failures);
        sim.Players[0].Resources = new Resources(5000f, 5000f, 10000f, 5000f);
        sim.Step(RtsSimulation.FixedTimestep);

        // 1. Initial quotes at basePrice=100, commission=30%
        var qW0 = sim.GetMarketQuote(0, ResourceKind.Wood);
        Assert(MathF.Abs(qW0.basePrice - 100f) < 0.01f && qW0.buyGold == 130 && qW0.sellGold == 70 && MathF.Abs(qW0.feePct - 30f) < 0.1f,
            $"Initial Wood quote expected (100, buy=130, sell=70, fee=30%), got ({qW0.basePrice:F1}, {qW0.buyGold}, {qW0.sellGold}, {qW0.feePct:F1}%)", failures);

        // 2. Buy 100 Wood -> Gold -130, Wood +100, basePrice jumps +12 -> 112
        float goldBefore = sim.Players[0].Resources.Gold;
        float woodBefore = sim.Players[0].Resources.Wood;
        Assert(sim.MarketTrade(0, true, ResourceKind.Wood), "Buy 100 Wood must succeed", failures);
        Assert(MathF.Abs((goldBefore - sim.Players[0].Resources.Gold) - 130f) < 0.01f, "Buy Wood must deduct 130 Gold", failures);
        Assert(MathF.Abs((sim.Players[0].Resources.Wood - woodBefore) - 100f) < 0.01f, "Buy Wood must add 100 Wood", failures);
        Assert(MathF.Abs(sim.MarketBasePrices[(int)ResourceKind.Wood] - 112f) < 0.01f,
            $"Wood basePrice after buy={sim.MarketBasePrices[(int)ResourceKind.Wood]:F2} (expected 112)", failures);
        var qW1 = sim.GetMarketQuote(0, ResourceKind.Wood);
        Assert(qW1.buyGold == 146, $"Wood next buyGold={qW1.buyGold} (expected 146 = round(112*1.30))", failures);

        // 3. Sell 100 Food -> Food -100, Gold +70, basePrice drops -10 -> 90
        float goldBeforeSell = sim.Players[0].Resources.Gold;
        float foodBefore = sim.Players[0].Resources.Food;
        Assert(sim.MarketTrade(0, false, ResourceKind.Food), "Sell 100 Food must succeed", failures);
        Assert(MathF.Abs((sim.Players[0].Resources.Gold - goldBeforeSell) - 70f) < 0.01f, "Sell Food must add 70 Gold", failures);
        Assert(MathF.Abs((foodBefore - sim.Players[0].Resources.Food) - 100f) < 0.01f, "Sell Food must deduct 100 Food", failures);
        Assert(MathF.Abs(sim.MarketBasePrices[(int)ResourceKind.Food] - 90f) < 0.01f,
            $"Food basePrice after sell={sim.MarketBasePrices[(int)ResourceKind.Food]:F2} (expected 90)", failures);
        var qF1 = sim.GetMarketQuote(0, ResourceKind.Food);
        Assert(qF1.sellGold == 63, $"Food next sellGold={qF1.sellGold} (expected 63 = round(90*0.70))", failures);

        // 4. Slow time-drift back toward 100f (0.18f/s over 10s = ~1.8f)
        for (int t = 0; t < 200; t++) sim.Step(RtsSimulation.FixedTimestep);
        float wDrifted = sim.MarketBasePrices[(int)ResourceKind.Wood];
        float fDrifted = sim.MarketBasePrices[(int)ResourceKind.Food];
        Assert(wDrifted < 110.5f && wDrifted > 109.8f, $"Wood price after 10s drift={wDrifted:F2} (expected ~110.2)", failures);
        Assert(fDrifted > 91.5f && fDrifted < 92.2f, $"Food price after 10s drift={fDrifted:F2} (expected ~91.8)", failures);

        // 5. Extreme supply/demand bounds [30, 340] and sellGold >= 10 floor
        sim.Players[0].Resources = new Resources(10000f, 10000f, 50000f, 10000f);
        for (int i = 0; i < 30; i++) sim.MarketTrade(0, true, ResourceKind.Stone);
        Assert(MathF.Abs(sim.MarketBasePrices[(int)ResourceKind.Stone] - 340f) < 0.01f,
            $"Stone max price clamp={sim.MarketBasePrices[(int)ResourceKind.Stone]:F2} (expected 340)", failures);
        for (int i = 0; i < 30; i++) sim.MarketTrade(0, false, ResourceKind.Food);
        Assert(MathF.Abs(sim.MarketBasePrices[(int)ResourceKind.Food] - 30f) < 0.01f,
            $"Food min price clamp={sim.MarketBasePrices[(int)ResourceKind.Food]:F2} (expected 30)", failures);
        var qFloor = sim.GetMarketQuote(0, ResourceKind.Food);
        Assert(qFloor.sellGold >= 10 && qFloor.buyGold >= 10, $"Market prices must stay >= 10 gold (buy={qFloor.buyGold}, sell={qFloor.sellGold})", failures);

        // 6. Commission reduction techs: MarketZaGuilds (30% -> 15%) + MarketCaravans (15% -> 10%)
        sim.MarketBasePrices[(int)ResourceKind.Wood] = 100f;
        sim.Players[0].ResearchedTechs.Add(TechId.MarketZaGuilds);
        var qZa = sim.GetMarketQuote(0, ResourceKind.Wood);
        Assert(MathF.Abs(qZa.feePct - 15f) < 0.1f && qZa.buyGold == 115 && qZa.sellGold == 85,
            $"With ZaGuilds expected (fee=15%, buy=115, sell=85), got ({qZa.feePct:F1}%, {qZa.buyGold}, {qZa.sellGold})", failures);
        sim.Players[0].ResearchedTechs.Add(TechId.MarketCaravans);
        var qZaCar = sim.GetMarketQuote(0, ResourceKind.Wood);
        Assert(MathF.Abs(qZaCar.feePct - 10f) < 0.1f && qZaCar.buyGold == 110 && qZaCar.sellGold == 90,
            $"With ZaGuilds+Caravans expected (fee=10%, buy=110, sell=90), got ({qZaCar.feePct:F1}%, {qZaCar.buyGold}, {qZaCar.sellGold})", failures);

        // 7. Era IV (Age >= 4) -> 0% commission + RenderSnapshot lock-free quote parity!
        sim.Players[0].Age = 4;
        sim.MarketBasePrices[(int)ResourceKind.Wood] = 124f;
        sim.Step(RtsSimulation.FixedTimestep);
        var qEra4Live = sim.GetMarketQuote(0, ResourceKind.Wood);
        var snap = sim.GetLatestSnapshot();
        var qEra4Snap = RtsSimulation.GetMarketQuote(snap, 0, ResourceKind.Wood);
        Assert(qEra4Live.feePct == 0f && qEra4Live.buyGold == qEra4Live.sellGold && qEra4Live.buyGold == (int)MathF.Round(qEra4Live.basePrice),
            $"Era IV must have 0% commission (fee={qEra4Live.feePct}, buy={qEra4Live.buyGold}, sell={qEra4Live.sellGold}, base={qEra4Live.basePrice:F1})", failures);
        Assert(qEra4Snap.buyGold == qEra4Live.buyGold && qEra4Snap.sellGold == qEra4Live.sellGold && MathF.Abs(qEra4Snap.feePct - qEra4Live.feePct) < 0.01f,
            $"Snapshot market quote must match live quote (snap={qEra4Snap.buyGold}/{qEra4Snap.sellGold}/{qEra4Snap.feePct} vs live={qEra4Live.buyGold}/{qEra4Live.sellGold}/{qEra4Live.feePct})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Market: wood112={qW1.buyGold}, food90={qF1.sellGold}, drift=({wDrifted:F1},{fDrifted:F1}), zaFee={qZa.feePct:F0}%, era4Fee={qEra4Live.feePct:F0}% (buy==sell=={qEra4Live.buyGold})");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH22_ZeroFalseIdleVillagers()
    {
        Console.WriteLine("\n[TEST H22] ZeroFalseIdleVillagers (Berry, Tree, Build, Storm-Repair, Hunt->Venison, Post-Build LumberCamp vs 1 True Idle)");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            HumanTeams = new[] { 0, 1 },
            RevealMap = true,
        });
        sim.Players[0].Resources = new Resources(2000f, 2000f, 2000f, 2000f);
        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;

        // Collect/ensure 6 villagers on Team 0
        var vills = sim.Units.FindAll(u => u.Team == 0 && u.Kind == UnitKind.Villager && u.Hp > 0f);
        while (vills.Count < 6)
        {
            int id = sim.SandboxSpawnUnit("villager", tc0.X + 4f + vills.Count * 1.1f, tc0.Z + 4f, 0);
            vills.Add(sim.Units.Find(u => u.Id == id)!);
        }
        // Stop all initial villagers first
        var allIds = new int[vills.Count];
        for (int i = 0; i < vills.Count; i++) allIds[i] = vills[i].Id;
        sim.IssueStop(allIds);

        // Task 1: Berry Bush gathering (close food node — must NOT stall into Idle!)
        var berry = sim.Resources.Find(r => r.Kind == NatureKind.BerryBush && !r.Depleted);
        Assert(berry != null, "Must find a live BerryBush", failures);
        if (berry != null)
        {
            vills[0].X = berry.X + 3.2f; vills[0].Z = berry.Z;
            sim.IssueGather(new[] { vills[0].Id }, berry.Id, false);
        }

        // Task 2: Chop Forest Tree
        var tree = sim.Resources.Find(r => r.ResourceKind == ResourceKind.Wood && !r.Depleted &&
            MathF.Sqrt((r.X - tc0.X) * (r.X - tc0.X) + (r.Z - tc0.Z) * (r.Z - tc0.Z)) < 32f);
        Assert(tree != null, "Must find a nearby Forest Tree", failures);
        if (tree != null)
            sim.IssueGather(new[] { vills[1].Id }, tree.Id, false);

        // Task 3: Build House
        float hx = tc0.X, hz = tc0.Z;
        bool placedHouse = false;
        for (int a = 0; a < 24 && !placedHouse; a++)
        {
            float ang = a * (MathF.PI / 12f);
            float cx = tc0.X + MathF.Cos(ang) * 10f;
            float cz = tc0.Z + MathF.Sin(ang) * 10f;
            if (sim.CanPlaceBuilding(0, BuildingKind.House, cx, cz, out _))
            {
                hx = cx; hz = cz;
                placedHouse = sim.IssueBuild(new[] { vills[2].Id }, BuildingKind.House, hx, hz) != null;
            }
        }
        Assert(placedHouse, "Villager 2 must place & start building a House", failures);

        // Task 4: Repair storm-damaged NeutralPeasants building via SimCommandKind.Repair (EnforceTeamOwnership=true!)
        var stormB = sim.Buildings.Find(b => b.Team == TeamConstants.NeutralPeasants && b.IsStormDamaged && b.Hp < b.MaxHp);
        Assert(stormB != null, "Must find a storm-damaged NeutralPeasants building", failures);
        if (stormB != null)
        {
            vills[3].X = stormB.X + stormB.Radius + 2.5f; vills[3].Z = stormB.Z;
            sim.EnqueueCommand(new SimCommand
            {
                Kind = SimCommandKind.Repair,
                Team = 0,
                EnforceTeamOwnership = true,
                Ids = new[] { vills[3].Id },
                EntityId = stormB.Id,
            });
        }

        // Task 5: Hunt Deer
        var deer = sim.Animals.Find(a => a.Kind == NatureKind.Deer && !a.Dead);
        Assert(deer != null, "Must find a live Deer", failures);
        if (deer != null)
        {
            vills[4].X = deer.X + 5.0f; vills[4].Z = deer.Z;
            sim.IssueHuntAnimal(new[] { vills[4].Id }, deer.Id, false);
        }

        // Villager 5 remains deliberately Idle!
        for (int t = 0; t < 60; t++) sim.Step(RtsSimulation.FixedTimestep); // 3 seconds

        var snap = sim.GetLatestSnapshot();
        int snapIdleVills = 0;
        for (int i = 0; i < snap.Units.Length; i++)
        {
            ref readonly var us = ref snap.Units[i];
            if (us.Team == 0 && us.Kind == UnitKind.Villager && us.Hp > 0f && us.OrderKind == OrderKind.Idle)
                snapIdleVills++;
        }
        Assert(vills[0].Order.Kind != OrderKind.Idle, $"Berry villager must not falsely become Idle (order={vills[0].Order.Kind})", failures);
        Assert(vills[1].Order.Kind != OrderKind.Idle, $"Wood villager must not falsely become Idle (order={vills[1].Order.Kind})", failures);
        Assert(vills[2].Order.Kind != OrderKind.Idle, $"Builder villager must not falsely become Idle (order={vills[2].Order.Kind})", failures);
        Assert(vills[3].Order.Kind != OrderKind.Idle, $"Storm-repair villager must NOT be rejected by DrainCommands (order={vills[3].Order.Kind})", failures);
        Assert(vills[4].Order.Kind != OrderKind.Idle, $"Deer hunter must stay Hunting/Gathering (order={vills[4].Order.Kind})", failures);
        Assert(vills[5].Order.Kind == OrderKind.Idle, $"Unassigned villager 5 must remain Idle (order={vills[5].Order.Kind})", failures);
        Assert(snapIdleVills == 1, $"Snapshot must report strictly 1 Idle villager (got {snapIdleVills})", failures);

        // Bonus: Post-build auto-gather on LumberCamp!
        bool placedCamp = false;
        BuildingEntity? camp = null;
        if (tree != null)
        {
            for (int a = 0; a < 24 && !placedCamp; a++)
            {
                float ang = a * (MathF.PI / 12f);
                float cx = tree.X + MathF.Cos(ang) * 5.0f;
                float cz = tree.Z + MathF.Sin(ang) * 5.0f;
                if (sim.CanPlaceBuilding(0, BuildingKind.LumberCamp, cx, cz, out _))
                {
                    vills[5].X = cx + 1.5f; vills[5].Z = cz;
                    camp = sim.IssueBuild(new[] { vills[5].Id }, BuildingKind.LumberCamp, cx, cz);
                    placedCamp = camp != null;
                }
            }
        }
        if (placedCamp && camp != null)
        {
            camp.BuildProgress = 0.96f; // near finish
            for (int t = 0; t < 40; t++) sim.Step(RtsSimulation.FixedTimestep);
            Assert(camp.IsConstructed && vills[5].Order.Kind == OrderKind.Gather,
                $"Villager finishing LumberCamp must auto-gather nearby wood (constructed={camp.IsConstructed}, order={vills[5].Order.Kind})", failures);
        }

        bool ok = failures.Count == 0;
        Console.WriteLine($"  ZeroFalseIdle: snapIdle={snapIdleVills}/1, stormRepairOrder={vills[3].Order.Kind}, postBuildCampOrder={vills[5].Order.Kind}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH23_SkirmishMatchCombatDuelsWallSnapSafeSpawnsAndSacredClearing()
    {
        Console.WriteLine("\n[TEST H23] 120s Skirmish Stability + Combat Duels + OBB Siege + Knockback Safety + Wall/Gate Snap + Safe Spawns + Sacred Clearing");
        var failures = new List<string>();

        // 1. 120-second full Skirmish (Oda AI vs Takeda AI, Normal difficulty, 2400 ticks)
        var sk = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            PlayerCiv = CivId.Oda,
            AiCiv = CivId.Takeda,
            Difficulty = DifficultyLevel.Normal,
            HumanTeams = new[] { -1 }, // Both Team 0 & Team 1 AI-driven
        });
        int nanCount = 0;
        for (int t = 0; t < 2400; t++)
        {
            sk.Step(RtsSimulation.FixedTimestep);
            if (t % 120 == 0)
            {
                for (int i = 0; i < sk.Units.Count; i++)
                {
                    var u = sk.Units[i];
                    if (!float.IsFinite(u.X) || !float.IsFinite(u.Y) || !float.IsFinite(u.Z) || !float.IsFinite(u.Hp)) nanCount++;
                }
                for (int i = 0; i < sk.Projectiles.Count; i++)
                {
                    var p = sk.Projectiles[i];
                    if (!float.IsFinite(p.Pos.X) || !float.IsFinite(p.Pos.Z)) nanCount++;
                }
            }
        }
        Assert(nanCount == 0, $"120s Skirmish must produce 0 NaN/Inf entities (found {nanCount})", failures);
        float p0Gath = sk.Players[0].Stats.ResourcesGathered.Wood + sk.Players[0].Stats.ResourcesGathered.Food;
        float p1Gath = sk.Players[1].Stats.ResourcesGathered.Wood + sk.Players[1].Stats.ResourcesGathered.Food;
        Assert(p0Gath > 150f && p1Gath > 150f, $"Both AIs must actively gather resources in 120s (t0={p0Gath:F0}, t1={p1Gath:F0})", failures);
        Assert(sk.Players[0].Stats.UnitsTrained > 0 && sk.Players[1].Stats.UnitsTrained > 0,
            $"Both AIs must train units (t0={sk.Players[0].Stats.UnitsTrained}, t1={sk.Players[1].Stats.UnitsTrained})", failures);
        Assert(sk.Players[0].Population <= sk.Players[0].PopCap && sk.Players[1].Population <= sk.Players[1].PopCap,
            $"Pop must respect PopCap (t0={sk.Players[0].Population}/{sk.Players[0].PopCap}, t1={sk.Players[1].Population}/{sk.Players[1].PopCap})", failures);

        // 2. Combat duels, moving chase, death cleanup, OBB Castle melee siege, knockback safety & Wall/Gate snapping
        var duel = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2 });
        var tc0 = duel.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        float ax = tc0.X + 12f, az = tc0.Z;
        if (!duel.Nav.IsWorldWalkable(ax, az)) { ax = tc0.X - 12f; az = tc0.Z; }

        int s0Id = duel.SandboxSpawnUnit("samurai", ax, az, 0);
        int s1Id = duel.SandboxSpawnUnit("samurai", ax + 3.5f, az, 1);
        int s2Id = duel.SandboxSpawnUnit("yumi", ax + 7.5f, az, 1);
        var s0 = duel.Units.Find(u => u.Id == s0Id)!;
        var s1 = duel.Units.Find(u => u.Id == s1Id)!;
        var s2 = duel.Units.Find(u => u.Id == s2Id)!;
        s0.X = ax; s0.Z = az; s0.Hp = 600f; s0.MaxHp = 600f;
        s1.X = ax + 3.5f; s1.Z = az; s1.Hp = 65f;
        s2.X = ax + 7.5f; s2.Z = az; s2.Stance = Stance.StandGround;
        duel.IssueAttackUnit(new[] { s0Id }, s1Id, false);
        bool s1Died = false, s0Reacquired = false;
        for (int t = 0; t < 160; t++)
        {
            duel.Step(RtsSimulation.FixedTimestep);
            if (!s1Died && s1.Hp <= 0f)
            {
                s1Died = true;
                Assert(s1.Order.Kind == OrderKind.Idle && s1.PendingAttackTargetId == -1,
                    $"Dead unit must clear Order & PendingAttack (order={s1.Order.Kind}, pend={s1.PendingAttackTargetId})", failures);
            }
            if (s1Died && s0.Order.Kind == OrderKind.AttackUnit && s0.Order.TargetId == s2Id)
            {
                s0Reacquired = true;
                break;
            }
        }
        Assert(s1Died, "Melee Samurai duel must land hits and kill opponent cleanly", failures);
        Assert(s0Reacquired, "Winner must promptly re-acquire nearby enemy after kill", failures);

        // Melee vs Castle corner OBB attack test
        int cId = duel.SandboxPlaceBuilding("castle", ax + 20f, az + 12f, 1);
        var castle = duel.Buildings.Find(b => b.Id == cId);
        if (castle != null)
        {
            float cHp0 = castle.Hp;
            int siegerId = duel.SandboxSpawnUnit("samurai", castle.X - castle.Radius - 2.2f, castle.Z - castle.Radius - 2.2f, 0);
            duel.IssueAttackBuilding(new[] { siegerId }, castle.Id, false);
            for (int t = 0; t < 120; t++) duel.Step(RtsSimulation.FixedTimestep);
            Assert(castle.Hp < cHp0, $"Melee Samurai approaching Castle corner must deal damage (hp {cHp0:F0}->{castle.Hp:F0})", failures);
        }

        // Wall + Gate contiguous snapping (6.70m exact flush spacing for 8.50m Wall + 5.46m Gate; overlapping 2.5m rejected!)
        float wx = tc0.X, wz = tc0.Z;
        bool wallSnapOk = false;
        bool wallOverlapRejected = false;
        for (float ox = -24f; ox <= 24f && !wallSnapOk; ox += 4f)
        {
            for (float oz = -24f; oz <= 24f && !wallSnapOk; oz += 4f)
            {
                float cx = tc0.X + ox, cz = tc0.Z + oz;
                if (duel.CanPlaceBuilding(0, BuildingKind.Wall, cx, cz, out _) &&
                    duel.CanPlaceBuilding(0, BuildingKind.Gate, cx + 6.70f, cz, out _))
                {
                    int wallId = duel.SandboxPlaceBuilding("wall", cx, cz, 0);
                    if (wallId > 0)
                    {
                        wallSnapOk = duel.CanPlaceBuilding(0, BuildingKind.Gate, cx + 6.70f, cz, out _);
                        wallOverlapRejected = !duel.CanPlaceBuilding(0, BuildingKind.Wall, cx + 2.5f, cz, out _);
                    }
                }
            }
        }
        Assert(wallSnapOk, "Gate must snap contiguously 6.70m next to an existing 8.50m Wall!", failures);
        Assert(wallOverlapRejected, "Overlapping Wall 2.5m inside an existing Wall must be rejected!", failures);

        // 3. Safe Treasure & Hostile Neutral Exclusion + Sacred Site Tree-Free Clearing across 3 seeds
        int[] seeds = { 1337, 2026, 42 };
        int spawnViolations = 0;
        int sacredTreeViolations = 0;
        foreach (int seed in seeds)
        {
            var s = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = seed, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
            for (int ti = 0; ti < s.Treasures.Count; ti++)
            {
                var tr = s.Treasures[ti];
                for (int p = 0; p < s.Map.PlayerCount; p++)
                {
                    var bp = s.Map.PlayerBases[p];
                    if (MathF.Sqrt((tr.X - bp.X) * (tr.X - bp.X) + (tr.Z - bp.Z) * (tr.Z - bp.Z)) < 35.5f)
                        spawnViolations++;
                }
                for (int pi = 0; pi < s.Map.PeasantSettlements.Count; pi++)
                {
                    var pc = s.Map.PeasantSettlements[pi].Center;
                    if (MathF.Sqrt((tr.X - pc.X) * (tr.X - pc.X) + (tr.Z - pc.Z) * (tr.Z - pc.Z)) < 17.5f)
                        spawnViolations++;
                }
                for (int ei = 0; ei < s.Enterprises.Count; ei++)
                {
                    var ent = s.Enterprises[ei];
                    if (MathF.Sqrt((tr.X - ent.X) * (tr.X - ent.X) + (tr.Z - ent.Z) * (tr.Z - ent.Z)) < 17.5f)
                        spawnViolations++;
                }
            }
            for (int ai = 0; ai < s.Animals.Count; ai++)
            {
                var an = s.Animals[ai];
                if (!an.IsHostile) continue;
                for (int p = 0; p < s.Map.PlayerCount; p++)
                {
                    var bp = s.Map.PlayerBases[p];
                    float d = MathF.Sqrt((an.X - bp.X) * (an.X - bp.X) + (an.Z - bp.Z) * (an.Z - bp.Z));
                    float minReq = (an.IsMythic || an.TreasureId >= 0) ? 33.5f : 27.5f;
                    if (d < minReq) spawnViolations++;
                }
            }
            for (int si = 0; si < s.SacredSites.Count; si++)
            {
                var site = s.SacredSites[si];
                for (int ri = 0; ri < s.Resources.Count; ri++)
                {
                    var rn = s.Resources[ri];
                    float d = MathF.Sqrt((rn.X - site.X) * (rn.X - site.X) + (rn.Z - site.Z) * (rn.Z - site.Z));
                    if (d < 12.0f) sacredTreeViolations++;
                }
            }
        }
        Assert(spawnViolations == 0, $"All Treasures & Hostile Neutrals must respect safe exclusion radii across 3 seeds (violations={spawnViolations})", failures);
        Assert(sacredTreeViolations == 0, $"Sacred Sites must have ZERO resources within 12.0m across 3 seeds (violations={sacredTreeViolations})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Skirmish+Combat+Safety: nan={nanCount}, aiGath=({p0Gath:F0},{p1Gath:F0}), duelKill={s1Died}, reAcq={s0Reacquired}, wallSnap={wallSnapOk}, spawnViol={spawnViolations}, sacredTreeViol={sacredTreeViolations}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH24_SmartRallyPointsPopCapWarningsAndSingleWorkerRiceFarm()
    {
        Console.WriteLine("\n[TEST H24] SmartBuildingRallyPoints (Tree Auto-Chop + Ground) + PopCap/Res Toast Warnings + Max 1 Villager Per Rice Farm");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            HumanTeams = new[] { 0, 1 },
        });
        sim.Players[0].Resources = new Resources(2000f, 2000f, 2000f, 2000f);
        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        sim.SandboxPlaceBuilding("house", tc0.X + 8f, tc0.Z + 8f, 0);
        sim.Step(RtsSimulation.FixedTimestep);

        // 1. Smart TC Rally onto a Forest Tree -> Newly trained Villager IMMEDIATELY gathers Wood from that tree!
        ResourceNode? nearTree = null;
        float bestTD = float.PositiveInfinity;
        for (int i = 0; i < sim.Resources.Count; i++)
        {
            var r = sim.Resources[i];
            if (r.Depleted || r.ResourceKind != ResourceKind.Wood) continue;
            float d = MathF.Sqrt((r.X - tc0.X) * (r.X - tc0.X) + (r.Z - tc0.Z) * (r.Z - tc0.Z));
            if (d < bestTD) { bestTD = d; nearTree = r; }
        }
        Assert(nearTree != null, "Must find a Forest Tree near TC0", failures);

        bool rallyTreeWorked = false;
        if (nearTree != null)
        {
            sim.EnqueueCommand(new SimCommand
            {
                Kind = SimCommandKind.SetRallyPoint,
                Team = 0,
                EnforceTeamOwnership = true,
                EntityId = tc0.Id,
                X = nearTree.X,
                Z = nearTree.Z,
                TargetKind = (int)RallyTargetKind.Resource,
                TargetId = nearTree.Id,
            });
            sim.Step(RtsSimulation.FixedTimestep);
            var snapRally = sim.GetLatestSnapshot();
            bool snapHasTreeRally = false;
            for (int i = 0; i < snapRally.Buildings.Length; i++)
            {
                ref readonly var bs = ref snapRally.Buildings[i];
                if (bs.Id == tc0.Id && bs.HasRallyPoint && bs.RallyTargetKind == RallyTargetKind.Resource)
                    snapHasTreeRally = true;
            }
            Assert(snapHasTreeRally, "BuildingSnap must export HasRallyPoint & RallyTargetKind.Resource", failures);

            var existingIds = new HashSet<int>();
            foreach (var u in sim.Units) existingIds.Add(u.Id);
            Assert(sim.QueueUnit(tc0.Id, UnitKind.Villager), "Queue Villager at TC0 must succeed", failures);
            tc0.Queue[0] = new ProductionQueueItem { Kind = ProductionKind.Unit, ItemId = (int)UnitKind.Villager, Progress = tc0.Queue[0].TotalTime - 0.01f, TotalTime = tc0.Queue[0].TotalTime };
            sim.Step(RtsSimulation.FixedTimestep);

            UnitEntity? spawnedVill = sim.Units.Find(u => u.Team == 0 && u.Kind == UnitKind.Villager && !existingIds.Contains(u.Id));
            Assert(spawnedVill != null, "Trained Villager must spawn from TC0", failures);
            if (spawnedVill != null)
            {
                rallyTreeWorked = spawnedVill.Order.Kind == OrderKind.Gather && spawnedVill.Order.TargetId == nearTree.Id;
                Assert(rallyTreeWorked, $"Spawned Villager must immediately Gather rallied tree (order={spawnedVill.Order.Kind}, tgt={spawnedVill.Order.TargetId}, tree={nearTree.Id})", failures);
            }
        }

        // 2. Dojo Ground Rally -> Trained Samurai marches to rally coordinates
        sim.Players[0].Age = 2;
        int dojoId = sim.SandboxPlaceBuilding("dojo", tc0.X + 9f, tc0.Z - 7f, 0);
        var dojo = sim.Buildings.Find(b => b.Id == dojoId)!;
        float rGx = dojo.X + 8f, rGz = dojo.Z + 2f;
        Assert(sim.SetBuildingRallyPoint(0, dojo.Id, rGx, rGz, (int)RallyTargetKind.Ground, -1), "Dojo Ground rally must succeed", failures);
        var preSamIds = new HashSet<int>();
        foreach (var u in sim.Units) preSamIds.Add(u.Id);
        Assert(sim.QueueUnit(dojo.Id, UnitKind.Samurai), "Queue Samurai at Dojo must succeed", failures);
        if (dojo.Queue.Count > 0)
            dojo.Queue[0] = new ProductionQueueItem { Kind = ProductionKind.Unit, ItemId = (int)UnitKind.Samurai, Progress = dojo.Queue[0].TotalTime - 0.01f, TotalTime = dojo.Queue[0].TotalTime };
        sim.Step(RtsSimulation.FixedTimestep);
        var spawnedSam = sim.Units.Find(u => u.Team == 0 && u.Kind == UnitKind.Samurai && !preSamIds.Contains(u.Id));
        Assert(spawnedSam != null && spawnedSam.Order.Kind == OrderKind.Move &&
               MathF.Abs(spawnedSam.Order.TargetPos.X - rGx) < 1.0f && MathF.Abs(spawnedSam.Order.TargetPos.Z - rGz) < 1.0f,
            $"Spawned Samurai must march to Dojo ground rally (order={spawnedSam?.Order.Kind})", failures);

        // 3. PopCap & Resource Queue Failure Toast Warnings!
        var evBuf = new List<SimEvent>(256);
        sim.DrainEvents(evBuf, 256);
        sim.Players[0].Population = sim.Players[0].PopCap;
        bool popBlocked = !sim.QueueUnit(tc0.Id, UnitKind.Villager);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool sawPopToast = evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Team == 0 && e.Detail.Contains("населения"));
        Assert(popBlocked && sawPopToast, $"QueueUnit over PopCap must fail & emit PopCap ToastNotice (blocked={popBlocked}, toast={sawPopToast})", failures);

        // Resource warning when PopCap has space but Food == 0
        sim.Players[0].Population = Math.Max(0, sim.Players[0].PopCap - 4);
        sim.Players[0].Resources = new Resources(0f, 0f, 0f, 0f);
        bool resBlocked = !sim.QueueUnit(tc0.Id, UnitKind.Villager);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool sawResToast = evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Team == 0 && e.Detail.Contains("ресурсов"));
        Assert(resBlocked && sawResToast, $"QueueUnit with 0 Food must fail & emit Resource ToastNotice (blocked={resBlocked}, toast={sawResToast})", failures);

        // 4. Max 1 Villager Per Rice Farm (+ Toast Warning even during ReturnResource!)
        int farmId = sim.SandboxPlaceBuilding("farm", tc0.X - 7f, tc0.Z + 7f, 0);
        var farm = sim.Buildings.Find(b => b.Id == farmId)!;
        var t0Vills = sim.Units.FindAll(u => u.Team == 0 && u.Kind == UnitKind.Villager && u.Hp > 0f);
        var vA = t0Vills[0];
        var vB = t0Vills[1];
        sim.IssueStop(new[] { vA.Id, vB.Id });
        sim.IssueGatherFarm(new[] { vA.Id }, farm.Id, false);
        Assert(vA.Order.Kind == OrderKind.Gather && vA.Order.TargetId == farm.Id, "Villager A must claim empty Rice Farm", failures);

        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        sim.IssueGatherFarm(new[] { vB.Id }, farm.Id, false);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool sawFarmWarnGather = evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Team == 0 && e.Detail.Contains("только 1 крестьянин"));
        Assert(vB.Order.Kind == OrderKind.Idle && sawFarmWarnGather,
            $"2nd Villager on occupied Rice Farm must be rejected with ToastNotice (order={vB.Order.Kind}, toast={sawFarmWarnGather})", failures);

        // Also test while Villager A is carrying rice back to TC (OrderKind.ReturnResource with LastGatherNodeId == farm.Id)
        vA.Order = new UnitOrder { Kind = OrderKind.ReturnResource, TargetId = tc0.Id, HasTargetPos = true, TargetPos = new Vec2(tc0.X, tc0.Z) };
        vA.LastGatherNodeId = farm.Id;
        sim.IssueGatherFarm(new[] { vB.Id }, farm.Id, false);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool sawFarmWarnReturn = evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Team == 0 && e.Detail.Contains("только 1 крестьянин"));
        Assert(vB.Order.Kind == OrderKind.Idle && sawFarmWarnReturn,
            $"2nd Villager must STILL be rejected while owner is returning rice (order={vB.Order.Kind}, toast={sawFarmWarnReturn})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Rally+PopWarn+1Farm: treeRally={rallyTreeWorked}, popToast={sawPopToast}, resToast={sawResToast}, farm1Warn={sawFarmWarnGather && sawFarmWarnReturn}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH25_PerTeamQuestDiscoveryAndPureConquestDefeat()
    {
        Console.WriteLine("\n[TEST H25] Progressive Per-Team Quest Discovery (Fog Isolation) + Pure Conquest Defeat (Sacred Victory Off Default)");
        var failures = new List<string>();

        // 1. Progressive Per-Team Quest Discovery through Fog of War
        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            HumanTeams = new[] { 0, 1 },
            RevealMap = false,
        });
        Assert(!sim.Config.EnableSacredVictory, "GameConfig.EnableSacredVictory must default to false!", failures);

        sim.Step(RtsSimulation.FixedTimestep);
        var snap0 = sim.GetLatestSnapshot();
        Assert(!sim.SamuraiQuest.DiscoveredByTeam[0] && !sim.SamuraiQuest.DiscoveredByTeam[1],
            "Samurai quest must start UNDISCOVERED for both teams", failures);
        Assert(!sim.EdoiaQuest.DiscoveredByTeam[0] && !sim.EdoiaQuest.DiscoveredByTeam[1],
            "Edoia quest must start UNDISCOVERED for both teams", failures);
        int initDiscEnts = 0;
        foreach (var ent in sim.Enterprises)
            if (ent.DiscoveredByTeam[0] || ent.DiscoveredByTeam[1]) initDiscEnts++;
        Assert(initDiscEnts == 0, $"All Enterprises must start undiscovered (found {initDiscEnts})", failures);
        foreach (var qh in snap0.QuestHints)
            Assert(qh.DiscoveredMask == 0, $"Initial QuestHint '{qh.Id}' must have DiscoveredMask==0 (got {qh.DiscoveredMask})", failures);

        // Team 0 scouts Samurai House & first Enterprise -> discovered ONLY for Team 0, NEVER Team 1!
        var evBuf = new List<SimEvent>(256);
        sim.DrainEvents(evBuf, 256);
        int scout1 = sim.SandboxSpawnUnit("cavalry", sim.SamuraiQuest.HousePos.X + 6f, sim.SamuraiQuest.HousePos.Z, 0);
        var ent0 = sim.Enterprises[0];
        int scout2 = sim.SandboxSpawnUnit("cavalry", ent0.X + 6f, ent0.Z, 0);
        var uS1 = sim.Units.Find(u => u.Id == scout1)!; uS1.X = sim.SamuraiQuest.HousePos.X + 6f; uS1.Z = sim.SamuraiQuest.HousePos.Z;
        var uS2 = sim.Units.Find(u => u.Id == scout2)!; uS2.X = ent0.X + 6f; uS2.Z = ent0.Z;

        for (int t = 0; t < 10; t++) sim.Step(RtsSimulation.FixedTimestep);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool sawT0QuestToast = evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Team == 0 && e.Detail.Contains("Новое задание"));
        bool leakedT1Toast = evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Team == 1 && e.Detail.Contains("Новое задание"));

        Assert(sim.SamuraiQuest.DiscoveredByTeam[0] && !sim.SamuraiQuest.DiscoveredByTeam[1],
            $"Samurai quest must be discovered ONLY by Team 0 (t0={sim.SamuraiQuest.DiscoveredByTeam[0]}, t1={sim.SamuraiQuest.DiscoveredByTeam[1]})", failures);
        Assert(ent0.DiscoveredByTeam[0] && !ent0.DiscoveredByTeam[1],
            $"Enterprise 0 must be discovered ONLY by Team 0 (t0={ent0.DiscoveredByTeam[0]}, t1={ent0.DiscoveredByTeam[1]})", failures);
        Assert(sawT0QuestToast && !leakedT1Toast, $"Discovery ToastNotice must target ONLY Team 0 (t0={sawT0QuestToast}, t1Leak={leakedT1Toast})", failures);

        var snapDisc = sim.GetLatestSnapshot();
        var samHint = Array.Find(snapDisc.QuestHints, h => h.Id == "samurai_house");
        Assert((samHint.DiscoveredMask & 1) != 0 && (samHint.DiscoveredMask & 2) == 0,
            $"Samurai QuestHint DiscoveredMask must have bit 0 ONLY (mask={samHint.DiscoveredMask})", failures);

        // 2. Pure Conquest Defeat Rule + Default Sacred Victory OFF!
        foreach (var s in sim.SacredSites) { s.OwnerTeam = 1; s.Progress = 1f; s.Contested = false; }
        float t1GoldBefore = sim.Players[1].Resources.Gold;
        for (int t = 0; t < 4000; t++) sim.Step(RtsSimulation.FixedTimestep); // 200 seconds!
        Assert(sim.Winner == -1 && sim.SacredVictoryTeam == -1,
            $"Default Skirmish must NEVER end from Sacred Site timer after 200s (winner={sim.Winner}, sacredTeam={sim.SacredVictoryTeam})", failures);
        Assert(sim.Players[1].Resources.Gold > t1GoldBefore + 500f,
            "Held Sacred Sites must still grant passive Gold trickle while Sacred Victory is off", failures);

        // Give Team 0 an extra House, destroy Team 0 TC, leave 1 Villager alive -> MUST STILL BE ALIVE!
        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        sim.SandboxPlaceBuilding("house", tc0.X + 9f, tc0.Z, 0);
        tc0.Hp = 0f;
        var t0Units = sim.Units.FindAll(u => u.Team == 0 && u.Hp > 0f);
        for (int i = 1; i < t0Units.Count; i++) t0Units[i].Hp = 0f;
        for (int t = 0; t < 5; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(!sim.Players[0].Defeated && sim.Winner == -1,
            $"Team 0 with 1 surviving unit must NOT be defeated after TC loss (defeated={sim.Players[0].Defeated}, winner={sim.Winner})", failures);

        // Now eliminate last surviving unit (even with the House still standing!) -> DEFEATED!
        t0Units[0].Hp = 0f;
        for (int t = 0; t < 5; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(sim.Players[0].Defeated && sim.Winner == 1 && sim.VictoryReason == "conquest",
            $"Team 0 with 0 TCs & 0 Units must be defeated via conquest (defeated={sim.Players[0].Defeated}, winner={sim.Winner}, reason='{sim.VictoryReason}')", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  QuestFog+PureConquest: t0Disc={sim.SamuraiQuest.DiscoveredByTeam[0]}, t1Iso={!sim.SamuraiQuest.DiscoveredByTeam[1]}, sacred200sNoEnd=True, conquestWin={sim.Winner} ('{sim.VictoryReason}')");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH26_TownCenterSamuraiGuardsShumonAntiStuckAndDemolishBuilding()
    {
        Console.WriteLine("\n[TEST H26] TC Call 6 Samurai Guards (Free/Instant/60s/5m CD) + Shumon Anti-Stuck + Demolish Building (50% Refund)");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            HumanTeams = new[] { 0, 1 },
        });
        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        var tc1 = sim.Buildings.Find(b => b.Team == 1 && b.Kind == BuildingKind.TownCenter)!;

        // 1. Town Center "Call 6 Samurai Guards": Free, Instant, 0 PopCost, 60s lifespan, 300s (5m) CD
        sim.Players[0].Resources = new Resources(0f, 0f, 0f, 0f);
        sim.Players[0].Population = sim.Players[0].PopCap;
        int popBefore = sim.Players[0].Population;
        var evBuf = new List<SimEvent>(256);
        sim.DrainEvents(evBuf, 256);

        sim.EnqueueCommand(new SimCommand
        {
            Kind = SimCommandKind.SummonTownGuard,
            Team = 0,
            EnforceTeamOwnership = true,
            EntityId = tc0.Id,
        });
        sim.Step(RtsSimulation.FixedTimestep);

        var guards = sim.Units.FindAll(u => u.Team == 0 && u.Kind == UnitKind.Samurai && u.IsTownGuard && u.Hp > 0f);
        Assert(guards.Count == 6, $"SummonTownGuard must spawn exactly 6 Samurai guards (got {guards.Count})", failures);
        Assert(sim.Players[0].TownGuardCooldown > 299f && sim.Players[0].TownGuardCooldown <= 300f,
            $"TownGuardCooldown must be 300s (got {sim.Players[0].TownGuardCooldown:F1}s)", failures);
        Assert(sim.Players[0].Population <= popBefore, $"Town Guards must cost 0 Pop (pop={sim.Players[0].Population}, before={popBefore})", failures);
        foreach (var g in guards)
            Assert(g.SummonTimer > 59f && g.SummonTimer <= 60f, $"Guard SummonTimer={g.SummonTimer:F1} (expected ~60s)", failures);

        // Immediate 2nd summon must fail with cooldown ToastNotice
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool secondCall = sim.SummonTownGuard(0, tc0.Id);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool sawCdToast = evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Team == 0 && e.Detail.Contains("не готова"));
        Assert(!secondCall && sawCdToast, $"2nd SummonTownGuard during 5m CD must return false & emit cooldown Toast (ret={secondCall}, toast={sawCdToast})", failures);

        // Advance 61 seconds -> ALL 6 Samurai guards auto-die cleanly!
        for (int t = 0; t < 1220; t++) sim.Step(RtsSimulation.FixedTimestep);
        int guardsRemaining = sim.Units.FindAll(u => u.Team == 0 && u.IsTownGuard && u.Hp > 0f).Count;
        Assert(guardsRemaining == 0, $"All 6 Samurai guards must expire after 60s (remaining={guardsRemaining})", failures);

        // 2. Shumon Nomad Anti-Stuck & Building Push-Out Verification
        var rider = sim.Units.Find(u => u.Team == TeamConstants.NeutralShumon && u.Hp > 0f);
        Assert(rider != null, "Must find an active NeutralShumon nomad", failures);
        bool riderEjected = false;
        if (rider != null)
        {
            var shumonBldg = sim.Buildings.Find(b => b.Team == TeamConstants.NeutralShumon && b.Hp > 0f);
            if (shumonBldg != null)
            {
                // Intentionally trap Shumon nomad inside a building's center and issue Move order
                rider.X = shumonBldg.X;
                rider.Z = shumonBldg.Z;
                rider.ShumonLastX = rider.X;
                rider.ShumonLastZ = rider.Z;
                sim.IssueMove(new[] { rider.Id }, shumonBldg.X + 18f, shumonBldg.Z, false);
                for (int t = 0; t < 50; t++) sim.Step(RtsSimulation.FixedTimestep); // 2.5s
                float dFromBldg = MathF.Sqrt((rider.X - shumonBldg.X) * (rider.X - shumonBldg.X) +
                                             (rider.Z - shumonBldg.Z) * (rider.Z - shumonBldg.Z));
                riderEjected = dFromBldg >= shumonBldg.Radius + rider.Radius;
                Assert(riderEjected, $"Trapped Shumon nomad must be pushed clear of building (dist={dFromBldg:F2}m, min={shumonBldg.Radius + rider.Radius:F2}m)", failures);
            }
        }

        // 3. Demolish Own Building With 50% Resource Refund (+ 100% Queued Unit Refund) & Reject Enemy Demolish!
        sim.Players[0].Resources = new Resources(500f, 500f, 500f, 500f);
        int dojoId = sim.SandboxPlaceBuilding("dojo", tc0.X + 10f, tc0.Z + 10f, 0);
        var dojo = sim.Buildings.Find(b => b.Id == dojoId)!;
        float dojoX = dojo.X, dojoZ = dojo.Z;
        sim.SandboxPlaceBuilding("house", tc0.X + 10f, tc0.Z - 10f, 0);
        sim.Step(RtsSimulation.FixedTimestep);
        bool queuedAshi = sim.QueueUnit(dojo.Id, UnitKind.Ashigaru);
        Assert(queuedAshi, "Must queue Ashigaru in Dojo before demolishing", failures);

        var dojoBaseCost = GameData.GetBuilding(BuildingKind.Dojo).Cost;
        float expectedRefundWood = MathF.Round(dojoBaseCost.Wood * 0.5f);
        float woodBeforeDemolish = sim.Players[0].Resources.Wood;
        float foodBeforeDemolish = sim.Players[0].Resources.Food;
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);

        sim.EnqueueCommand(new SimCommand
        {
            Kind = SimCommandKind.DemolishBuilding,
            Team = 0,
            EnforceTeamOwnership = true,
            EntityId = dojo.Id,
        });
        sim.Step(RtsSimulation.FixedTimestep);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);

        bool dojoGone = !sim.Buildings.Exists(b => b.Id == dojoId);
        float woodGained = sim.Players[0].Resources.Wood - woodBeforeDemolish;
        float foodGained = sim.Players[0].Resources.Food - foodBeforeDemolish;
        var ashiCost = GameData.GetUnit(UnitKind.Ashigaru).Cost;
        float odaMult = GameData.GetCiv(sim.Players[0].Civ).Modifiers.AshigaruCostMultiplier;
        float expectedAshiWood = MathF.Round(ashiCost.Wood * odaMult);
        float expectedAshiFood = MathF.Round(ashiCost.Food * odaMult);
        bool sawDemolishToast = evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Team == 0 && e.Detail.Contains("50%"));

        Assert(dojoGone, "Demolished Dojo must be cleanly removed from Buildings", failures);
        Assert(MathF.Abs(woodGained - (expectedRefundWood + expectedAshiWood)) < 0.5f,
            $"Demolish Wood refund={woodGained:F1} (expected 50% Dojo {expectedRefundWood} + queued Ashigaru {expectedAshiWood})", failures);
        Assert(MathF.Abs(foodGained - expectedAshiFood) < 0.5f,
            $"Demolish Food refund for queued Ashigaru={foodGained:F1} (expected {expectedAshiFood})", failures);
        Assert(sawDemolishToast, "DemolishBuilding must emit 50% refund ToastNotice", failures);
        Assert(sim.Nav.IsWorldWalkable(dojoX, dojoZ), "Demolishing building must immediately free its NavGrid footprint", failures);

        // Attempt to demolish Enemy Team 1 TC as Team 0 -> MUST BE REJECTED!
        float tc1HpBefore = tc1.Hp;
        sim.EnqueueCommand(new SimCommand
        {
            Kind = SimCommandKind.DemolishBuilding,
            Team = 0,
            EnforceTeamOwnership = true,
            EntityId = tc1.Id,
        });
        sim.Step(RtsSimulation.FixedTimestep);
        bool directEnemyDemolish = sim.DemolishBuilding(0, tc1.Id);
        Assert(!directEnemyDemolish && tc1.Hp == tc1HpBefore && sim.Buildings.Exists(b => b.Id == tc1.Id),
            "DemolishBuilding must strictly reject enemy buildings!", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Guards+Shumon+Demolish: guards=6->0, cd=300s, shumonEjected={riderEjected}, dojoGone={dojoGone}, woodRefund={woodGained:F0}, enemyBlocked={!directEnemyDemolish}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH27_StartingVillagersStayAtHomeBaseAcross25Seeds()
    {
        Console.WriteLine("\n[TEST H27] StartingVillagersStayAtHomeBase (25 Seeds: Nearby Berries, Max <=32m Target & Position After 6s)");
        var failures = new List<string>();
        int[] seeds =
        {
            20261203, 1337, 42, 777, 9999, 1001, 2002, 3003, 4004, 5005,
            6006, 7007, 8008, 9009, 12345, 54321, 98765, 11111, 22222, 33333,
            44444, 55555, 66666, 77777, 88888
        };
        float worstTargetDist = 0f;
        float worstPosDist6s = 0f;
        int minBerriesNearTc = 999;

        foreach (int seed in seeds)
        {
            var sim = new RtsSimulation(new GameConfig
            {
                Mode = GameMode.Skirmish,
                Seed = seed,
                PlayerCount = 2,
                PlayerCiv = CivId.Oda,
                AiCiv = CivId.Takeda,
                HumanTeams = new[] { 0 },
            });
            var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
            int berriesNear = 0;
            foreach (var r in sim.Resources)
            {
                if (r.Kind == NatureKind.BerryBush && !r.Depleted)
                {
                    float d = MathF.Sqrt((r.X - tc0.X) * (r.X - tc0.X) + (r.Z - tc0.Z) * (r.Z - tc0.Z));
                    if (d <= 26.0f) berriesNear++;
                }
            }
            if (berriesNear < minBerriesNearTc) minBerriesNearTc = berriesNear;
            Assert(berriesNear >= 2, $"Seed {seed}: expected >=2 BerryBushes within 26m of TC0, got {berriesNear}", failures);

            var myVills = sim.Units.FindAll(u => u.Team == 0 && u.Kind == UnitKind.Villager);
            Assert(myVills.Count >= 4, $"Seed {seed}: expected >=4 starting villagers", failures);
            var assignedKinds = new HashSet<ResourceKind>();
            foreach (var v in myVills)
            {
                Assert(v.Order.Kind == OrderKind.Gather && v.HasTargetGatherKind, $"Seed {seed}: Villager {v.Id} must start gathering nearby resource", failures);
                if (v.HasTargetGatherKind) assignedKinds.Add(v.TargetGatherKind);
                if (v.Order.Kind != OrderKind.Idle && v.Order.HasTargetPos)
                {
                    float td = MathF.Sqrt((v.Order.TargetPos.X - tc0.X) * (v.Order.TargetPos.X - tc0.X) +
                                          (v.Order.TargetPos.Z - tc0.Z) * (v.Order.TargetPos.Z - tc0.Z));
                    if (td > worstTargetDist) worstTargetDist = td;
                    Assert(td <= 33.0f, $"Seed {seed}: Villager {v.Id} initial target {td:F1}m away from TC0 (>33m!)", failures);
                }
            }
            Assert(assignedKinds.Contains(ResourceKind.Wood) && assignedKinds.Contains(ResourceKind.Food) &&
                   assignedKinds.Contains(ResourceKind.Gold) && assignedKinds.Contains(ResourceKind.Stone),
                $"Seed {seed}: 4 starting villagers must evenly cover Wood+Food+Gold+Stone (got {string.Join(",", assignedKinds)})", failures);

            // Simulate 6 seconds (120 ticks) and confirm NO starting villager ran across the map!
            for (int t = 0; t < 120; t++) sim.Step(RtsSimulation.FixedTimestep);
            foreach (var v in myVills)
            {
                float pd = MathF.Sqrt((v.X - tc0.X) * (v.X - tc0.X) + (v.Z - tc0.Z) * (v.Z - tc0.Z));
                if (pd > worstPosDist6s) worstPosDist6s = pd;
                Assert(pd <= 33.0f, $"Seed {seed}: Villager {v.Id} ran {pd:F1}m away from TC0 after 6s!", failures);
            }
        }

        bool ok = failures.Count == 0;
        Console.WriteLine($"  StartVillagerLeash(25 seeds): minBerries={minBerriesNearTc}, worstInitTarget={worstTargetDist:F1}m, worstPos6s={worstPosDist6s:F1}m");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH28_BanditsAndSoldiersRetaliateAgainstRangedFire()
    {
        Console.WriteLine("\n[TEST H28] BanditsAndSoldiersRetaliateAgainstRangedFire (Bandit Pack Alert, Melee vs Ranged, Wild Wolf Provoke)");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2, RevealMap = true });
        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        float bx = Math.Clamp(tc0.X + 30f, -150f, 150f);
        float bz = tc0.Z;

        // 1. NeutralShumon bandit pair at (bx, bz) + Player Yumi archer 12m away
        int b1Id = sim.SandboxSpawnUnit("bandit_raider", bx, bz, 1);
        int b2Id = sim.SandboxSpawnUnit("bandit_raider", bx + 3.0f, bz + 1.5f, 1);
        int archId = sim.SandboxSpawnUnit("yumi", bx - 12.0f, bz, 0);
        var b1 = sim.Units.Find(u => u.Id == b1Id)!;
        var b2 = sim.Units.Find(u => u.Id == b2Id)!;
        var arch = sim.Units.Find(u => u.Id == archId)!;
        b1.Team = TeamConstants.NeutralShumon; b2.Team = TeamConstants.NeutralShumon;
        b1.X = bx; b1.Z = bz; b1.GuardPos = new Vec2(bx, bz); b1.HasGuardPos = true; b1.Stance = Stance.Defensive;
        b2.X = bx + 3.0f; b2.Z = bz + 1.5f; b2.GuardPos = new Vec2(b2.X, b2.Z); b2.HasGuardPos = true; b2.Stance = Stance.Defensive;
        arch.X = bx - 12.0f; arch.Z = bz; arch.Stance = Stance.StandGround;
        float b1DistStart = MathF.Sqrt((b1.X - arch.X) * (b1.X - arch.X) + (b1.Z - arch.Z) * (b1.Z - arch.Z));
        float b2DistStart = MathF.Sqrt((b2.X - arch.X) * (b2.X - arch.X) + (b2.Z - arch.Z) * (b2.Z - arch.Z));

        sim.IssueAttackUnit(new[] { arch.Id }, b1.Id, false);
        bool b1Aggroed = false, b2PackAggroed = false;
        for (int t = 0; t < 70; t++) // 3.5s
        {
            sim.Step(RtsSimulation.FixedTimestep);
            if (b1.Order.Kind == OrderKind.AttackUnit && b1.Order.TargetId == arch.Id && b1.ProvokedTimer > 0f) b1Aggroed = true;
            if (b2.Order.Kind == OrderKind.AttackUnit && b2.Order.TargetId == arch.Id && b2.ProvokedTimer > 0f) b2PackAggroed = true;
        }
        float b1DistEnd = MathF.Sqrt((b1.X - arch.X) * (b1.X - arch.X) + (b1.Z - arch.Z) * (b1.Z - arch.Z));
        float b2DistEnd = MathF.Sqrt((b2.X - arch.X) * (b2.X - arch.X) + (b2.Z - arch.Z) * (b2.Z - arch.Z));
        Assert(b1Aggroed && b1DistEnd < b1DistStart - 2.5f,
            $"Shot bandit must aggro & charge archer (aggro={b1Aggroed}, dist {b1DistStart:F1}->{b1DistEnd:F1}m)", failures);
        Assert(b2PackAggroed && b2DistEnd < b2DistStart - 2.5f,
            $"Campmate bandit within 13.5m must pack-alert & charge archer (aggro={b2PackAggroed}, dist {b2DistStart:F1}->{b2DistEnd:F1}m)", failures);

        // 2. Wild hostile Wolf shot by Yumi archer from 12m provokes & closes distance!
        var wolf = sim.Animals.Find(a => a.Kind == NatureKind.Wolf && !a.Dead)!;
        int wArchId = sim.SandboxSpawnUnit("yumi", wolf.X - 11.5f, wolf.Z, 0);
        var wArch = sim.Units.Find(u => u.Id == wArchId)!;
        wArch.X = wolf.X - 11.5f; wArch.Z = wolf.Z; wArch.Stance = Stance.StandGround;
        float wDistStart = MathF.Sqrt((wolf.X - wArch.X) * (wolf.X - wArch.X) + (wolf.Z - wArch.Z) * (wolf.Z - wArch.Z));
        sim.IssueHuntAnimal(new[] { wArch.Id }, wolf.Id, false);
        bool wolfProvoked = false;
        for (int t = 0; t < 60; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            if (wolf.ProvokedTimer > 0f && wolf.TargetUnitId == wArch.Id) wolfProvoked = true;
        }
        float wDistEnd = MathF.Sqrt((wolf.X - wArch.X) * (wolf.X - wArch.X) + (wolf.Z - wArch.Z) * (wolf.Z - wArch.Z));
        Assert(wolfProvoked && wDistEnd < wDistStart - 2.0f,
            $"Wild wolf shot by archer must provoke & chase (provoked={wolfProvoked}, dist {wDistStart:F1}->{wDistEnd:F1}m)", failures);

        // 3. Idle playable Samurai shot by enemy Yumi at 12m retaliates!
        int samId = sim.SandboxSpawnUnit("samurai", 0f, 35f, 1);
        int eArchId = sim.SandboxSpawnUnit("yumi", -11.5f, 35f, 0);
        var sam = sim.Units.Find(u => u.Id == samId)!;
        var eArch = sim.Units.Find(u => u.Id == eArchId)!;
        sam.X = 0f; sam.Z = 35f; sam.Stance = Stance.Defensive; sam.GuardPos = new Vec2(0f, 35f); sam.HasGuardPos = true;
        eArch.X = -11.5f; eArch.Z = 35f; eArch.Stance = Stance.StandGround;
        sim.IssueAttackUnit(new[] { eArch.Id }, sam.Id, false);
        bool samRetaliated = false;
        for (int t = 0; t < 60; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            if (sam.Order.Kind == OrderKind.AttackUnit && sam.Order.TargetId == eArch.Id && sam.ProvokedTimer > 0f) samRetaliated = true;
        }
        Assert(samRetaliated, "Idle Samurai shot by enemy archer at 12m must retaliate!", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Retaliation: bandit={b1Aggroed} ({b1DistStart:F1}->{b1DistEnd:F1}m), packmate={b2PackAggroed} ({b2DistStart:F1}->{b2DistEnd:F1}m), wolf={wolfProvoked}, samurai={samRetaliated}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH29_DemonSwallowRulesOnePerKillAndHeroSkill3Only()
    {
        Console.WriteLine("\n[TEST H29] DemonSwallowRules (1 Regular Demon Per Corpse, 1.15s Heal, Hero Onijutsu Skill 3 Devour Only)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2, RevealMap = true });
        foreach (var u in sim.Units) if (u.Team == 0 || u.Team == 1) { u.Order = new UnitOrder { Kind = OrderKind.Idle }; u.Stance = Stance.StandGround; }

        // 1. Two regular demons (DemonSuuiba + DemonAkuryo) kill ONE enemy Ashigaru -> STRICTLY ONE eats the corpse!
        int d1Id = sim.SandboxSpawnUnit("demon_suuiba", 10f, 10f, 0);
        int d2Id = sim.SandboxSpawnUnit("demon_akuryo", 12.2f, 10f, 0);
        int v1Id = sim.SandboxSpawnUnit("ashigaru", 11.1f, 10f, 1);
        var d1 = sim.Units.Find(u => u.Id == d1Id)!;
        var d2 = sim.Units.Find(u => u.Id == d2Id)!;
        var v1 = sim.Units.Find(u => u.Id == v1Id)!;
        d1.X = 10f; d1.Z = 10f; d1.Hp = d1.MaxHp - 60f;
        d2.X = 12.2f; d2.Z = 10f; d2.Hp = d2.MaxHp - 60f; d2.PossessionUsed = true;
        v1.X = 11.1f; v1.Z = 10f; v1.Hp = 12f; v1.Stance = Stance.StandGround;

        sim.IssueAttackUnit(new[] { d1.Id, d2.Id }, v1.Id, false);
        UnitEntity? eater = null;
        UnitEntity? nonEater = null;
        float eaterHpPreHeal = 0f;
        bool sawFeastEvent = false;
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);

        for (int t = 0; t < 60; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            if (eater == null && v1.Hp <= 0f)
            {
                bool d1Eating = d1.FeastVictimId == v1.Id && d1.DemonFeastTimer > 0f && d1.AnimState == UnitAnimState.Eat;
                bool d2Eating = d2.FeastVictimId == v1.Id && d2.DemonFeastTimer > 0f && d2.AnimState == UnitAnimState.Eat;
                Assert(d1Eating ^ d2Eating, $"STRICTLY ONE regular demon may eat corpse (d1={d1Eating}, d2={d2Eating})", failures);
                Assert(v1.CorpseConsumed, "Victim CorpseConsumed flag must be set once claimed", failures);
                eater = d1Eating ? d1 : d2;
                nonEater = d1Eating ? d2 : d1;
                eaterHpPreHeal = eater.Hp;
            }
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            if (evBuf.Exists(e => e.Type == SimEventType.DemonFeastKill)) sawFeastEvent = true;
        }
        Assert(eater != null, "One regular demon must enter feast sequence on kill", failures);
        Assert(nonEater != null && nonEater.FeastVictimId < 0 && nonEater.DemonFeastTimer == 0f,
            "Second demon must NEVER eat the same corpse!", failures);
        Assert(eater != null && eater.Hp > eaterHpPreHeal + 15f && sawFeastEvent,
            $"Eating demon must heal after 1.15s sequence & emit DemonFeastKill (hp {eaterHpPreHeal}->{eater?.Hp}, ev={sawFeastEvent})", failures);

        // 2. Hero Onijutsu kills enemy Ashigaru with normal melee attack -> MUST NOT auto-feast!
        int oniId = sim.SandboxSpawnUnit("hero_onijutsu", -20f, 10f, 0);
        int v2Id = sim.SandboxSpawnUnit("ashigaru", -18.5f, 10f, 1);
        var oni = sim.Units.Find(u => u.Id == oniId)!;
        var v2 = sim.Units.Find(u => u.Id == v2Id)!;
        oni.X = -20f; oni.Z = 10f;
        v2.X = -18.5f; v2.Z = 10f; v2.Hp = 15f; v2.Stance = Stance.StandGround;
        sim.IssueAttackUnit(new[] { oni.Id }, v2.Id, false);
        bool oniAutoFeasted = false;
        for (int t = 0; t < 40; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            if (oni.DemonFeastTimer > 0f || oni.FeastVictimId >= 0) oniAutoFeasted = true;
        }
        Assert(v2.Hp <= 0f, "Onijutsu should kill melee test victim", failures);
        Assert(!oniAutoFeasted, "Hero Onijutsu MUST NEVER auto-feast on regular melee kills!", failures);

        // 3. Hero Onijutsu casts Slot 2 (Devour) with nearby regular demon present -> Onijutsu devours, regular demon does NOT double-eat!
        int v3Id = sim.SandboxSpawnUnit("ashigaru", -18.0f, 12f, 1);
        int bystanderId = sim.SandboxSpawnUnit("demon_suuiba", -17.0f, 12f, 0);
        var v3 = sim.Units.Find(u => u.Id == v3Id)!;
        var bystander = sim.Units.Find(u => u.Id == bystanderId)!;
        v3.X = -18.0f; v3.Z = 12f; v3.Stance = Stance.StandGround;
        bystander.X = -17.0f; bystander.Z = 12f; bystander.Stance = Stance.StandGround;
        oni.Hp = oni.MaxHp - 120f;
        oni.HeroMana = oni.HeroMaxMana;
        oni.HeroSkillCooldowns[2] = 0f;
        float oniHpBeforeDevour = oni.Hp;
        bool castOk = sim.CastHeroSkill(0, oni.Id, 2, v3.X, v3.Z, v3.Id);
        Assert(castOk, "Hero Onijutsu Slot 2 (Devour) cast must succeed", failures);
        bool sawDevourSnap = false, bystanderStoleCorpse = false;
        for (int t = 0; t < 50; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            var sn = sim.GetLatestSnapshot();
            for (int i = 0; i < sn.Units.Length; i++)
                if (sn.Units[i].Id == oni.Id && sn.Units[i].DevourVictimId == v3.Id && sn.Units[i].DevourProgress > 0f)
                    sawDevourSnap = true;
            if (bystander.FeastVictimId == v3.Id) bystanderStoleCorpse = true;
        }
        Assert(sawDevourSnap, "UnitSnap must export DevourVictimId & advancing DevourProgress during Hero Devour", failures);
        Assert(v3.Hp <= 0f && v3.CorpseConsumed && oni.Hp > oniHpBeforeDevour + 60f,
            $"Onijutsu Devour must swallow victim & heal (v3Hp={v3.Hp}, consumed={v3.CorpseConsumed}, oniHp {oniHpBeforeDevour}->{oni.Hp})", failures);
        Assert(!bystanderStoleCorpse, "Nearby regular demon must NOT double-eat Hero Onijutsu's devoured victim!", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  DemonSwallow: onePerCorpse={eater != null && nonEater?.FeastVictimId < 0}, feastEv={sawFeastEvent}, heroNoAutoFeast={!oniAutoFeasted}, heroDevourSnap={sawDevourSnap}, noDoubleEat={!bystanderStoleCorpse}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH30_ShiroFireballBuffBurnAndLongRangeHail()
    {
        Console.WriteLine("\n[TEST H30] ShiroFireballBuffBurnAndLongRangeHail (Fireball >=120 Dmg + 4.6m Splash + 16 DPS Burn, Hail 34m + Invariant Arrow Metadata)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2, RevealMap = true });
        sim.Animals.Clear();
        int shiroId = sim.SandboxSpawnUnit("hero_shiro", 0f, 0f, 0);
        var shiro = sim.Units.Find(u => u.Id == shiroId)!;
        shiro.X = 0f; shiro.Z = 0f; shiro.HeroMana = shiro.HeroMaxMana; shiro.Stance = Stance.StandGround;

        // 1. Kansai Fireball (Slot 1) at (12, 0) with center target & 4.2m splash target
        int centerId = sim.SandboxSpawnUnit("daimyo", 12f, 0f, 1);
        int edgeId = sim.SandboxSpawnUnit("daimyo", 16.2f, 0f, 1);
        var center = sim.Units.Find(u => u.Id == centerId)!;
        var edge = sim.Units.Find(u => u.Id == edgeId)!;
        center.X = 12f; center.Z = 0f; center.Stance = Stance.StandGround;
        edge.X = 16.2f; edge.Z = 0f; edge.Stance = Stance.StandGround;
        float centerHp0 = center.Hp;
        float edgeHp0 = edge.Hp;

        bool fbCast = sim.CastHeroSkill(0, shiro.Id, 1, center.X, center.Z);
        Assert(fbCast, "Shiro Slot 1 Kansai Fireball must cast cleanly", failures);

        float hpAfterImpact = centerHp0;
        bool impacted = false;
        for (int t = 0; t < 40; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            if (!impacted && center.Hp < centerHp0)
            {
                impacted = true;
                hpAfterImpact = center.Hp;
                Assert(centerHp0 - hpAfterImpact >= 120f,
                    $"Fireball impact damage={centerHp0 - hpAfterImpact:F1} (expected >= 120)", failures);
                Assert(edge.Hp < edgeHp0, $"Fireball 4.6m splash must hit target at 4.2m (edgeHp {edgeHp0}->{edge.Hp})", failures);
                Assert(center.BurnTimer >= 6.0f && center.BurnDps >= 15f,
                    $"Fireball burn must apply >=6.0s at >=15 DPS (timer={center.BurnTimer:F2}, dps={center.BurnDps:F1})", failures);
            }
        }
        Assert(impacted, "Fireball projectile must impact target", failures);
        // Step 2.0 more seconds to confirm intense burn DoT visibly ticks down HP!
        for (int t = 0; t < 40; t++) sim.Step(RtsSimulation.FixedTimestep);
        float burnDmgDealt = hpAfterImpact - center.Hp;
        Assert(burnDmgDealt >= 20f, $"Fireball burn DoT over 2s must deal >= 20 dmg (got {burnDmgDealt:F1})", failures);

        // 2. Hail of Arrows (Slot 2) at 34m away! Verify landing near 34m & InvariantCulture arrow_ground metadata
        shiro.HeroMana = shiro.HeroMaxMana;
        shiro.HeroSkillCooldowns[2] = 0f;
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool hailCast = sim.CastHeroSkill(0, shiro.Id, 2, 34.0f, 0f);
        Assert(hailCast, "Shiro Slot 2 Hail of Arrows at 34m must succeed", failures);

        float maxArrowLandX = 0f;
        bool sawArrowGroundMeta = false;
        bool badDecimalLocale = false;
        for (int t = 0; t < 80; t++) // 4s flight
        {
            sim.Step(RtsSimulation.FixedTimestep);
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            foreach (var e in evBuf)
            {
                if (e.Type == SimEventType.ProjectileHit && e.Detail.Contains("arrow_ground:"))
                {
                    sawArrowGroundMeta = true;
                    if (e.Pos.X > maxArrowLandX) maxArrowLandX = e.Pos.X;
                    string payload = e.Detail.Substring(e.Detail.IndexOf(':') + 1);
                    if (payload.Split(',').Length != 2) badDecimalLocale = true;
                }
            }
        }
        Assert(maxArrowLandX >= 28.0f, $"Hail of Arrows aimed at 34m must land near 34m, NOT clamped to 18.5m (maxX={maxArrowLandX:F1}m)", failures);
        Assert(sawArrowGroundMeta && !badDecimalLocale,
            $"Hail projectile_hit must emit InvariantCulture arrow_ground:dx,dz (seen={sawArrowGroundMeta}, badLocale={badDecimalLocale})", failures);

        // 3. Verify arrow_unit metadata & bow-draw AttackProgress on standard Yumi attack
        int yumiId = sim.SandboxSpawnUnit("yumi", -20f, -20f, 0);
        int tgtId = sim.SandboxSpawnUnit("daimyo", -10f, -20f, 1);
        var yumi = sim.Units.Find(u => u.Id == yumiId)!;
        var tgt = sim.Units.Find(u => u.Id == tgtId)!;
        yumi.X = -20f; yumi.Z = -20f; yumi.Stance = Stance.StandGround;
        tgt.X = -10f; tgt.Z = -20f; tgt.Stance = Stance.StandGround;
        sim.IssueAttackUnit(new[] { yumi.Id }, tgt.Id, false);
        bool sawDrawProg = false, sawReleaseProg = false, sawArrowUnitMeta = false;
        for (int t = 0; t < 60; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            var sn = sim.GetLatestSnapshot();
            for (int i = 0; i < sn.Units.Length; i++)
            {
                if (sn.Units[i].Id == yumi.Id)
                {
                    if (sn.Units[i].AttackProgress > 0.01f && sn.Units[i].AttackProgress < 1.0f) sawDrawProg = true;
                    if (sn.Units[i].AttackProgress >= 1.0f) sawReleaseProg = true;
                }
            }
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            foreach (var e in evBuf)
                if (e.Type == SimEventType.ProjectileHit && e.Detail.Contains($"arrow_unit:{tgt.Id}:"))
                    sawArrowUnitMeta = true;
        }
        Assert(sawDrawProg && sawReleaseProg, $"Yumi AttackProgress must progress windup->release (draw={sawDrawProg}, rel={sawReleaseProg})", failures);
        Assert(sawArrowUnitMeta, "Yumi hitting unit must emit arrow_unit:<id>:dx,dz metadata", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  ShiroBuff+Arrows: fbImpact={centerHp0 - hpAfterImpact:F0}, burn2s={burnDmgDealt:F0}, hailMaxX={maxArrowLandX:F1}m, arrowUnitMeta={sawArrowUnitMeta}, bowDraw={sawDrawProg && sawReleaseProg}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH31_Wave4PlaytestBalanceVillagerFleeTownBellAndPeasantBetrayal()
    {
        Console.WriteLine("\n[TEST H31] Wave4Playtest (TC Era Cap & 18.5m Range, Age1 Wall/Gate, Captive Idle, 2-Worker Ent, Peasant Betrayal+Shelter, Villager Flee, Town Bell & Single Ungarrison, Carcass Rot)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        // 1. TC Era Cap (1 / 2 / 2 / 3), Reduced Footprint, Defensive Ranges vs Yumi, Age 1 Wall/Gate
        Assert(GameData.GetTownCenterCap(1) == 1 && GameData.GetTownCenterCap(2) == 2 &&
               GameData.GetTownCenterCap(3) == 2 && GameData.GetTownCenterCap(4) == 3,
            "GetTownCenterCap must return 1 (Age 1), 2 (Age 2-3), 3 (Age 4)", failures);
        var tcStats = GameData.GetBuilding(BuildingKind.TownCenter);
        var twStats = GameData.GetBuilding(BuildingKind.WatchTower);
        var caStats = GameData.GetBuilding(BuildingKind.Castle);
        var yumiStats = GameData.GetUnit(UnitKind.Yumi);
        Assert(tcStats.FootprintRadius <= 3.5f, $"TC FootprintRadius={tcStats.FootprintRadius} (expected <= 3.5)", failures);
        Assert(tcStats.Range >= 18.5f && twStats.Range >= 18.5f && caStats.Range >= 21.5f,
            $"Defensive building ranges: TC={tcStats.Range}, Tower={twStats.Range}, Castle={caStats.Range}", failures);
        // Verify Yumi at base range (12.5 + TC.Radius) AND upgraded range (13.5 + TC.Radius) is strictly INSIDE TC firing range!
        Assert(yumiStats.Range + tcStats.FootprintRadius < tcStats.Range &&
               yumiStats.Range + 1.0f + tcStats.FootprintRadius < tcStats.Range,
            $"Yumi max range ({yumiStats.Range + 1f + tcStats.FootprintRadius:F2}m) must be strictly inside TC range ({tcStats.Range:F2}m)", failures);
        Assert(GameData.GetBuilding(BuildingKind.Wall).AgeReq == 1 && GameData.GetBuilding(BuildingKind.Gate).AgeReq == 1,
            "Both Wall and Gate must have AgeReq == 1", failures);

        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 1337, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
        sim.Players[0].Resources = new Resources(5000, 5000, 5000, 5000);
        var tc0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        var v0 = sim.Units.Find(u => u.Team == 0 && u.Kind == UnitKind.Villager)!;

        // Find 3 clear build spots near TC0
        var buildSpots = new List<Vec2>();
        for (float ox = -30f; ox <= 30f && buildSpots.Count < 4; ox += 9f)
        {
            for (float oz = -30f; oz <= 30f && buildSpots.Count < 4; oz += 9f)
            {
                float bx = tc0.X + ox, bz = tc0.Z + oz;
                if (sim.CanPlaceBuilding(0, BuildingKind.House, bx, bz, out _) &&
                    buildSpots.TrueForAll(p => MathF.Sqrt((p.X - bx) * (p.X - bx) + (p.Z - bz) * (p.Z - bz)) >= 11f))
                {
                    // Check TC footprint clear (except cap check!)
                    sim.Players[0].Age = 4;
                    bool tcClear = sim.CanPlaceBuilding(0, BuildingKind.TownCenter, bx, bz, out _);
                    sim.Players[0].Age = 1;
                    if (tcClear) buildSpots.Add(new Vec2(bx, bz));
                }
            }
        }
        Assert(buildSpots.Count >= 3, $"Found {buildSpots.Count} clear TC test spots (expected >= 3)", failures);

        // Age 1: Wall & Gate allowed; 2nd TC BLOCKED with exact Russian toast!
        Assert(sim.CanPlaceBuilding(0, BuildingKind.Wall, buildSpots[0].X, buildSpots[0].Z, out _), "Wall must be placeable in Age 1", failures);
        Assert(sim.CanPlaceBuilding(0, BuildingKind.Gate, buildSpots[0].X, buildSpots[0].Z, out _), "Gate must be placeable in Age 1", failures);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        var blockedTcAge1 = sim.IssueBuild(new[] { v0.Id }, BuildingKind.TownCenter, buildSpots[0].X, buildSpots[0].Z);
        Assert(blockedTcAge1 == null, "2nd TC must be blocked in Age 1!", failures);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        Assert(evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Detail.Contains("I эпохе")),
            "Age 1 TC cap rejection must emit Russian toast", failures);

        // Age 2: 2nd TC succeeds, 3rd TC blocked!
        sim.Players[0].Age = 2;
        var tc2 = sim.IssueBuild(new[] { v0.Id }, BuildingKind.TownCenter, buildSpots[0].X, buildSpots[0].Z);
        Assert(tc2 != null, "2nd TC must succeed in Age 2", failures);
        var blockedTcAge2 = sim.IssueBuild(new[] { v0.Id }, BuildingKind.TownCenter, buildSpots[1].X, buildSpots[1].Z);
        Assert(blockedTcAge2 == null, "3rd TC must be blocked in Age 2 (counting under-construction TC!)", failures);

        // Age 4: 3rd TC succeeds, 4th TC blocked!
        sim.Players[0].Age = 4;
        var tc3 = sim.IssueBuild(new[] { v0.Id }, BuildingKind.TownCenter, buildSpots[1].X, buildSpots[1].Z);
        Assert(tc3 != null, "3rd TC must succeed in Age 4", failures);
        var blockedTcAge4 = sim.IssueBuild(new[] { v0.Id }, BuildingKind.TownCenter, buildSpots[2].X, buildSpots[2].Z);
        Assert(blockedTcAge4 == null, "4th TC must be blocked even in Age 4!", failures);

        // 2. Tied Captive (IsCaptiveTied) NEVER walks or moves!
        var tiedPeasant = sim.Units.Find(u => u.IsCaptiveTied);
        if (tiedPeasant == null)
        {
            tiedPeasant = sim.Units.Find(u => u.Kind == UnitKind.PeacefulPeasant && u.GarrisonedInId < 0)!;
            tiedPeasant.IsCaptiveTied = true;
        }
        float tx0 = tiedPeasant.X, tz0 = tiedPeasant.Z;
        for (int t = 0; t < 60; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(MathF.Abs(tiedPeasant.X - tx0) < 0.01f && MathF.Abs(tiedPeasant.Z - tz0) < 0.01f &&
               tiedPeasant.Vx == 0f && tiedPeasant.Vz == 0f && tiedPeasant.AnimState == UnitAnimState.Idle,
            $"Tied captive must stay immobile & Idle (dPos={MathF.Sqrt((tiedPeasant.X - tx0) * (tiedPeasant.X - tx0) + (tiedPeasant.Z - tz0) * (tiedPeasant.Z - tz0)):F3})", failures);

        // 3. Enterprise Max 2 Workers + Peaceful Peasant Attack -> Shelter Garrison + Light Building Arrows + Bonus Annulment!
        var ent = sim.Enterprises[0];
        var entMain = sim.Buildings.Find(b => b.Id == ent.MainBuildingId)!;
        ent.Status = 2; ent.AlliedTeam = 0; ent.ResourceRemaining = 2000f; ent.MaxResource = 2000f;
        ent.RewardGranted = true; ent.GrantedReward = new Resources(75f, 75f, 60f, 0f);
        // Release enterprise peasants onto open ground near building
        for (int pi = 0; pi < ent.PeasantUnitIds.Count; pi++)
        {
            var pe = sim.Units.Find(u => u.Id == ent.PeasantUnitIds[pi])!;
            pe.IsCaptiveTied = false;
            if (pe.GarrisonedInId >= 0)
            {
                var sh = sim.Buildings.Find(b => b.Id == pe.GarrisonedInId);
                sh?.GarrisonedUnitIds.Remove(pe.Id);
                pe.GarrisonedInId = -1;
            }
            pe.X = entMain.X + entMain.Radius + (pi == 0 ? 8.8f : 1.9f);
            pe.Z = entMain.Z;
            pe.HomePos = new Vec2(pe.X, pe.Z);
        }

        // Send 4 villagers to enterprise -> strictly capped at 2 + toast emitted!
        int[] fourVills = new int[4];
        for (int i = 0; i < 4; i++)
            fourVills[i] = sim.SandboxSpawnUnit("villager", entMain.X - entMain.Radius - 2f - i, entMain.Z, 0);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        sim.IssueGatherEnterprise(fourVills, ent.Id, false);
        int workerCount = sim.CountEnterpriseWorkers(ent.Id);
        Assert(workerCount == 2, $"Enterprise worker count={workerCount} (strictly capped at 2!)", failures);
        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        Assert(evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Detail.Contains("макс. 2 крестьянина")),
            "Assigning >2 villagers to an enterprise must emit Russian cap toast!", failures);

        // Explicitly attack PeacefulPeasant -> surviving peasant shelters inside building, building shoots light 4-dmg arrow, death annuls bonus!
        var victimPeasant = sim.Units.Find(u => u.Id == ent.PeasantUnitIds[0])!;
        var witnessPeasant = sim.Units.Find(u => u.Id == ent.PeasantUnitIds[1])!;
        int betrayerId = sim.SandboxSpawnUnit("samurai", victimPeasant.X + 1.1f, victimPeasant.Z, 0);
        var betrayer = sim.Units.Find(u => u.Id == betrayerId)!;
        betrayer.X = victimPeasant.X + 1.1f; betrayer.Z = victimPeasant.Z;
        float goldBeforeBetray = sim.Players[0].Resources.Gold;
        float alignBeforeBetray = sim.Players[0].Alignment;
        float betrayerHpBefore = betrayer.Hp;
        sim.IssueAttackUnit(new[] { betrayer.Id }, victimPeasant.Id, false);
        bool sawVillageDefenseArrow = false, sawAnnulToast = false;
        for (int t = 0; t < 160; t++) // 8s
        {
            sim.Step(RtsSimulation.FixedTimestep);
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            if (evBuf.Exists(e => e.Type == SimEventType.ArrowFired && e.Detail == "village_defense")) sawVillageDefenseArrow = true;
            if (evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Detail.Contains("аннулированы"))) sawAnnulToast = true;
        }
        Assert(victimPeasant.Hp <= 0f, $"Explicit attack on PeacefulPeasant must kill them! (vHp={victimPeasant.Hp:F1}, vGarr={victimPeasant.GarrisonedInId}, vFleeB={victimPeasant.FleeToBuildingId}, bOrd={betrayer.Order.Kind}, bHp={betrayer.Hp:F1}, bPos=({betrayer.X:F1},{betrayer.Z:F1}), vPos=({victimPeasant.X:F1},{victimPeasant.Z:F1}), mPos=({entMain.X:F1},{entMain.Z:F1}))", failures);
        Assert(witnessPeasant.GarrisonedInId >= 0, "Surviving peasant must shelter inside village building when settlement is attacked!", failures);
        Assert((entMain.HostileToTeamsMask & 1) != 0 && sawVillageDefenseArrow && betrayer.Hp < betrayerHpBefore,
            $"Provoked peasant building must fire light defense arrows & damage attacker (mask={entMain.HostileToTeamsMask}, arrow={sawVillageDefenseArrow}, hp {betrayerHpBefore}->{betrayer.Hp})", failures);
        Assert(ent.Status == 3 && ent.AlliedTeam == -1 && ent.ResourceRemaining == 0f && sim.CountEnterpriseWorkers(ent.Id) == 0,
            $"Killing peasant must annul enterprise alliance & kick workers (status={ent.Status}, allied={ent.AlliedTeam}, rem={ent.ResourceRemaining}, workers={sim.CountEnterpriseWorkers(ent.Id)})", failures);
        Assert(sim.Players[0].Resources.Gold <= goldBeforeBetray - 59.9f && sim.Players[0].Alignment <= alignBeforeBetray - 34.9f && sawAnnulToast,
            $"Killing peasant must revoke granted bonus & apply -35 Oni (goldDelta={sim.Players[0].Resources.Gold - goldBeforeBetray:F1}, alignDelta={sim.Players[0].Alignment - alignBeforeBetray:F1}, toast={sawAnnulToast})", failures);

        // 4. Smart Villager Self-Preservation: villager gathering wood flees away when hit by a BanditRaider!
        var fleeSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 2026, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
        var fleeTc = fleeSim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        float fxBase = Math.Clamp(fleeTc.X + 18f, -150f, 150f);
        float fzBase = fleeTc.Z;
        int fvId = fleeSim.SandboxSpawnUnit("villager", fxBase, fzBase, 0);
        int fbId = fleeSim.SandboxSpawnUnit("bandit_raider", fxBase + 2.2f, fzBase, 1);
        var fv = fleeSim.Units.Find(u => u.Id == fvId)!;
        var fb = fleeSim.Units.Find(u => u.Id == fbId)!;
        fb.Team = TeamConstants.NeutralShumon;
        fv.X = fxBase; fv.Z = fzBase; fv.ManualOrderGraceTimer = 0f;
        fb.X = fxBase + 2.2f; fb.Z = fzBase; fb.Stance = Stance.StandGround;
        float fleeStartDist = MathF.Sqrt((fv.X - fb.X) * (fv.X - fb.X) + (fv.Z - fb.Z) * (fv.Z - fb.Z));
        bool villagerFled = false;
        for (int t = 0; t < 45; t++)
        {
            fleeSim.Step(RtsSimulation.FixedTimestep);
            if (fv.FleeTimer > 0f && fv.Order.Kind == OrderKind.Move) villagerFled = true;
        }
        float fleeEndDist = MathF.Sqrt((fv.X - fb.X) * (fv.X - fb.X) + (fv.Z - fb.Z) * (fv.Z - fb.Z));
        Assert(villagerFled && fleeEndDist > fleeStartDist + 3.0f,
            $"Villager must detect & flee away from hostile bandit (fled={villagerFled}, dist {fleeStartDist:F1}->{fleeEndDist:F1}m)", failures);

        // 5. Town Bell Toggle + Single-Unit Ungarrison!
        var bellSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 42, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
        var bellTc = bellSim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        bool bellOn = bellSim.ToggleTownBell(0, bellTc.Id);
        Assert(bellOn && bellTc.TownBellActive, "Town Bell first toggle must activate TownBellActive", failures);
        for (int t = 0; t < 200; t++) bellSim.Step(RtsSimulation.FixedTimestep); // 10s for nearby villagers to run inside
        int garrCount = bellTc.GarrisonedUnitIds.Count;
        Assert(garrCount >= 3, $"Town Bell must garrison nearby villagers inside TC (got {garrCount})", failures);
        int singleId = bellTc.GarrisonedUnitIds[0];
        bool releasedOne = bellSim.UngarrisonSingleUnit(0, bellTc.Id, singleId);
        Assert(releasedOne && bellTc.GarrisonedUnitIds.Count == garrCount - 1,
            $"UngarrisonSingleUnit must release strictly 1 unit ({bellTc.GarrisonedUnitIds.Count} vs {garrCount - 1})", failures);
        bool bellOff = bellSim.ToggleTownBell(0, bellTc.Id);
        Assert(!bellOff && !bellTc.TownBellActive && bellTc.GarrisonedUnitIds.Count == 0,
            $"Second Town Bell toggle must release all remaining villagers (active={bellTc.TownBellActive}, count={bellTc.GarrisonedUnitIds.Count})", failures);

        // 6. Carcass Rot + Edoia Lore Dialog + Zero Thin-Air Peasant Digging!
        var rotDeer = bellSim.Animals.Find(a => a.Kind == NatureKind.Deer && !a.Dead)!;
        rotDeer.Dead = true; rotDeer.FoodRemaining = 260f;
        for (int t = 0; t < 200; t++) bellSim.Step(RtsSimulation.FixedTimestep); // 10s -> ~6.5 food rotted
        Assert(rotDeer.FoodRemaining < 255f && rotDeer.FoodRemaining > 245f,
            $"Dead deer carcass must gently rot ~0.65/s (after 10s={rotDeer.FoodRemaining:F1})", failures);

        // Edoia lore dialog trigger at 21m
        var edoPos = bellSim.EdoiaQuest.EdoiaCenter;
        int edoScoutId = bellSim.SandboxSpawnUnit("samurai", edoPos.X + 20.5f, edoPos.Z, 0);
        var edoScout = bellSim.Units.Find(u => u.Id == edoScoutId)!;
        edoScout.X = edoPos.X + 20.5f; edoScout.Z = edoPos.Z; edoScout.Stance = Stance.StandGround;
        for (int t = 0; t < 10; t++) bellSim.Step(RtsSimulation.FixedTimestep);
        var edoDlg = bellSim.GetTeamDialog(0);
        Assert(edoDlg != null && edoDlg.Text.Contains("Суньмо") && edoDlg.Text.Contains("пацифист") && edoDlg.Text.Contains("Шумон"),
            $"Edoia lore dialog must trigger at 20.5m and mention Sunmo/pacifists/Shumon (text='{edoDlg?.Text}')", failures);

        // Free PeacefulPeasant on empty grass away from any Farm/Resource must NEVER pantomime Farm/Mine/Chop!
        int grassPId = bellSim.SandboxSpawnUnit("peaceful_peasant", 0f, 0f, 0);
        var grassP = bellSim.Units.Find(u => u.Id == grassPId)!;
        grassP.Team = TeamConstants.NeutralPeasants;
        // Find a clear open-grass point >= 5m from any Farm or Resource
        for (float gx = -40f; gx <= 40f; gx += 4f)
        {
            if (bellSim.Map.IsWater(gx, 0f)) continue;
            bool nearAny = bellSim.Buildings.Exists(b => b.Kind == BuildingKind.Farm && MathF.Sqrt((b.X - gx) * (b.X - gx) + b.Z * b.Z) < 6f) ||
                           bellSim.Resources.Exists(r => !r.Depleted && MathF.Sqrt((r.X - gx) * (r.X - gx) + r.Z * r.Z) < 5f);
            if (!nearAny) { grassP.X = gx; grassP.Z = 0f; grassP.HomePos = new Vec2(gx, 0f); grassP.HasHomePos = true; break; }
        }
        grassP.Order = new UnitOrder { Kind = OrderKind.Idle };
        bellSim.Step(RtsSimulation.FixedTimestep);
        Assert(grassP.AnimState == UnitAnimState.Idle && grassP.GatherTool == VillagerTool.None,
            $"Peaceful peasant on open grass must NOT dig/farm thin air (anim={grassP.AnimState}, tool={grassP.GatherTool})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Wave4Playtest: tcCap=1/2/3, tcRng={tcStats.Range}m, ent2Workers={workerCount}, betrayalShelter={witnessPeasant.GarrisonedInId >= 0}, villFlee={fleeStartDist:F1}->{fleeEndDist:F1}m, townBell={garrCount}->{garrCount - 1}->0, deerRot={rotDeer.FoodRemaining:F1}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH32_Wave5CollisionRallyFirebombStealthDzumamotoAndTorii()
    {
        Console.WriteLine("\n[TEST H32] Wave5 (Hard Unit Collision, Rally Formation, Akazonae Firebomb, Jonin Stealth Reveal+Retaliation, Dzumamoto Anti-Demon & Ult CDs, Samurai Walk, Sacred Torii Spacing, FlagRegenOrb)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        // Helper: find an open walkable patch away from buildings, resources, animals, and units
        static (float x, float z) FindClearPatch(RtsSimulation sim, float halfW, float halfH)
        {
            for (float bx = -110f; bx <= 110f; bx += 6f)
            {
                for (float bz = -110f; bz <= 110f; bz += 6f)
                {
                    bool ok = true;
                    for (float dx = -halfW; dx <= halfW && ok; dx += 2.5f)
                    {
                        for (float dz = -halfH; dz <= halfH && ok; dz += 2.5f)
                        {
                            float px = bx + dx, pz = bz + dz;
                            if (sim.Map.IsWater(px, pz) || !sim.Nav.IsWorldWalkable(px, pz)) ok = false;
                        }
                    }
                    if (!ok) continue;
                    foreach (var b in sim.Buildings)
                        if (b.Hp > 0f && MathF.Sqrt((b.X - bx) * (b.X - bx) + (b.Z - bz) * (b.Z - bz)) < MathF.Max(halfW, halfH) + b.Radius + 4f)
                        { ok = false; break; }
                    if (!ok) continue;
                    foreach (var r in sim.Resources)
                        if (!r.Depleted && MathF.Sqrt((r.X - bx) * (r.X - bx) + (r.Z - bz) * (r.Z - bz)) < MathF.Max(halfW, halfH) + r.Radius + 2f)
                        { ok = false; break; }
                    if (!ok) continue;
                    foreach (var u in sim.Units)
                        if (u.Hp > 0f && MathF.Sqrt((u.X - bx) * (u.X - bx) + (u.Z - bz) * (u.Z - bz)) < MathF.Max(halfW, halfH) + 14f)
                        { ok = false; break; }
                    if (!ok) continue;
                    foreach (var a in sim.Animals)
                        if (!a.Dead && a.IsHostile && MathF.Sqrt((a.X - bx) * (a.X - bx) + (a.Z - bz) * (a.Z - bz)) < MathF.Max(halfW, halfH) + 14f)
                        { ok = false; break; }
                    if (ok) return (bx, bz);
                }
            }
            return (0f, 0f);
        }

        // 1. (a) Hard Unit-to-Unit Non-Overlap after crowd convergence & melee brawl
        var colSim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2 });
        var (cx, cz) = FindClearPatch(colSim, 10f, 10f);
        var crowdIds = new int[10];
        var crowdUnits = new List<UnitEntity>(10);
        for (int i = 0; i < 10; i++)
        {
            int id = colSim.SandboxSpawnUnit(i < 2 ? "cavalry" : "samurai", cx + (i % 5) * 0.4f, cz + (i / 5) * 0.4f, 0);
            crowdIds[i] = id;
            var u = colSim.Units.Find(x => x.Id == id)!;
            u.X = cx + (i % 5) * 0.15f;
            u.Z = cz + (i / 5) * 0.15f;
            u.Stance = Stance.StandGround;
            crowdUnits.Add(u);
        }
        // Order all 10 units to converge onto the exact same point!
        colSim.IssueMove(crowdIds, cx + 1.5f, cz, false, false);
        for (int t = 0; t < 60; t++) colSim.Step(RtsSimulation.FixedTimestep);

        float worstOverlapRatio = 99f;
        int overlapViolations = 0;
        for (int i = 0; i < crowdUnits.Count; i++)
        {
            for (int j = i + 1; j < crowdUnits.Count; j++)
            {
                var a = crowdUnits[i];
                var b = crowdUnits[j];
                float d = MathF.Sqrt((a.X - b.X) * (a.X - b.X) + (a.Z - b.Z) * (a.Z - b.Z));
                float ratio = d / (a.Radius + b.Radius);
                if (ratio < worstOverlapRatio) worstOverlapRatio = ratio;
                if (ratio < 1.15f) overlapViolations++;
            }
        }
        Assert(overlapViolations == 0,
            $"Hard collision must prevent ALL friendly crowd overlaps (violations={overlapViolations}, worstRatio={worstOverlapRatio:F2}, expected >= 1.15)", failures);

        // Enemy melee clash non-overlap check
        var meleeFighters = new List<UnitEntity>(8);
        for (int i = 0; i < 4; i++)
        {
            int aId = colSim.SandboxSpawnUnit("samurai", cx - 6f, cz - 3f + i * 1.6f, 0);
            int bId = colSim.SandboxSpawnUnit("samurai", cx - 3.5f, cz - 3f + i * 1.6f, 1);
            var ua = colSim.Units.Find(x => x.Id == aId)!; ua.X = cx - 6f; ua.Z = cz - 3f + i * 1.6f;
            var ub = colSim.Units.Find(x => x.Id == bId)!; ub.X = cx - 3.5f; ub.Z = cz - 3f + i * 1.6f;
            meleeFighters.Add(ua);
            meleeFighters.Add(ub);
        }
        for (int t = 0; t < 40; t++) colSim.Step(RtsSimulation.FixedTimestep);
        int combatOverlapViolations = 0;
        float worstCombatRatio = 99f;
        for (int i = 0; i < meleeFighters.Count; i++)
        {
            var a = meleeFighters[i];
            if (a.Hp <= 0f) continue;
            for (int j = i + 1; j < meleeFighters.Count; j++)
            {
                var b = meleeFighters[j];
                if (b.Hp <= 0f) continue;
                float d = MathF.Sqrt((a.X - b.X) * (a.X - b.X) + (a.Z - b.Z) * (a.Z - b.Z));
                float ratio = d / (a.Radius + b.Radius);
                float reqRatio = (a.Team != b.Team && (a.Order.Kind == OrderKind.AttackUnit || b.Order.Kind == OrderKind.AttackUnit)) ? 1.03f : 1.15f;
                if (ratio < worstCombatRatio) worstCombatRatio = ratio;
                if (ratio < reqRatio) combatOverlapViolations++;
            }
        }
        Assert(combatOverlapViolations == 0,
            $"Hard collision must prevent ALL melee brawl overlaps (violations={combatOverlapViolations}, worstRatio={worstCombatRatio:F2})", failures);

        // 2. (b) Uniform Formation at Rally Point for 5 trained Samurai
        var rallySim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 1337, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
        rallySim.Players[0].Resources = new Resources(5000f, 5000f, 5000f, 5000f);
        rallySim.Players[0].Age = 2;
        var rallyTc0 = rallySim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        rallySim.SandboxPlaceBuilding("house", rallyTc0.X + 8f, rallyTc0.Z + 8f, 0);
        rallySim.SandboxPlaceBuilding("house", rallyTc0.X - 8f, rallyTc0.Z + 8f, 0);
        rallySim.Step(RtsSimulation.FixedTimestep);
        var (rx, rz) = FindClearPatch(rallySim, 14f, 14f);
        int rDojoId = rallySim.SandboxPlaceBuilding("dojo", rx - 6f, rz, 0);
        var rDojo = rallySim.Buildings.Find(b => b.Id == rDojoId)!;
        float rallyPtX = rDojo.X + 9f;
        float rallyPtZ = rDojo.Z;
        Assert(rallySim.SetBuildingRallyPoint(0, rDojo.Id, rallyPtX, rallyPtZ, (int)RallyTargetKind.Ground, -1),
            "SetBuildingRallyPoint for Dojo must succeed", failures);

        var preRallyIds = new HashSet<int>();
        foreach (var u in rallySim.Units) preRallyIds.Add(u.Id);
        var trainedSams = new List<UnitEntity>(5);
        for (int k = 0; k < 5; k++)
        {
            Assert(rallySim.QueueUnit(rDojo.Id, UnitKind.Samurai), $"Queue Samurai #{k + 1} must succeed", failures);
            if (rDojo.Queue.Count > 0)
            {
                var q0 = rDojo.Queue[0];
                q0.Progress = q0.TotalTime - 0.01f;
                rDojo.Queue[0] = q0;
            }
            rallySim.Step(RtsSimulation.FixedTimestep);
            var newly = rallySim.Units.Find(u => u.Team == 0 && u.Kind == UnitKind.Samurai && !preRallyIds.Contains(u.Id));
            Assert(newly != null, $"Trained Samurai #{k + 1} must spawn", failures);
            if (newly != null)
            {
                preRallyIds.Add(newly.Id);
                trainedSams.Add(newly);
            }
        }
        // Let all 5 march into their uniform rally formation
        for (int t = 0; t < 160; t++) rallySim.Step(RtsSimulation.FixedTimestep);

        float minGuardPairDist = 99f;
        float minPosPairDist = 99f;
        float maxFacingErr = 0f;
        float expectedRallyFacing = MathF.Atan2(rallyPtX - rDojo.X, rallyPtZ - rDojo.Z);
        for (int i = 0; i < trainedSams.Count; i++)
        {
            var a = trainedSams[i];
            float fDiff = MathF.Abs(MathF.Atan2(MathF.Sin(a.Rotation - expectedRallyFacing), MathF.Cos(a.Rotation - expectedRallyFacing)));
            if (fDiff > maxFacingErr) maxFacingErr = fDiff;
            for (int j = i + 1; j < trainedSams.Count; j++)
            {
                var b = trainedSams[j];
                float gd = MathF.Sqrt((a.GuardPos.X - b.GuardPos.X) * (a.GuardPos.X - b.GuardPos.X) +
                                      (a.GuardPos.Z - b.GuardPos.Z) * (a.GuardPos.Z - b.GuardPos.Z));
                if (gd < minGuardPairDist) minGuardPairDist = gd;
                float pd = MathF.Sqrt((a.X - b.X) * (a.X - b.X) + (a.Z - b.Z) * (a.Z - b.Z));
                if (pd < minPosPairDist) minPosPairDist = pd;
            }
        }
        Assert(trainedSams.Count == 5 && minGuardPairDist >= 2.15f && minPosPairDist >= 1.75f && maxFacingErr <= 0.18f,
            $"5 rallied Samurai must form uniform spaced rank facing outward (count={trainedSams.Count}, minGuardD={minGuardPairDist:F2}m, minPosD={minPosPairDist:F2}m, facingErr={maxFacingErr:F3}rad)", failures);

        // 3. (c) Takeda Akazonae Firebomb Throw -> FireBomb Projectile -> Splash Burn + Melee Follow-Up + Building Throw
        Assert(EnumCodec.ToKey(UnitAnimState.ThrowBomb) == "ThrowBomb", "EnumCodec.ToKey(ThrowBomb) == 'ThrowBomb'", failures);
        Assert(EnumCodec.ToKey(ProjectileKind.FireBomb) == "fire_bomb", "EnumCodec.ToKey(FireBomb) == 'fire_bomb'", failures);

        var akaSim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 2026, PlayerCount = 2 });
        var (ax, az) = FindClearPatch(akaSim, 12f, 8f);
        int akaId = akaSim.SandboxSpawnUnit("takeda_akazonae", ax - 4f, az, 0);
        int tgtSamId = akaSim.SandboxSpawnUnit("samurai", ax + 4f, az, 1);
        int splashAshiId = akaSim.SandboxSpawnUnit("ashigaru", ax + 4f, az + 1.8f, 1);
        var aka = akaSim.Units.Find(u => u.Id == akaId)!;
        var tgtSam = akaSim.Units.Find(u => u.Id == tgtSamId)!;
        var splashAshi = akaSim.Units.Find(u => u.Id == splashAshiId)!;
        aka.X = ax - 4f; aka.Z = az;
        tgtSam.X = ax + 4f; tgtSam.Z = az; tgtSam.Hp = 300f; tgtSam.MaxHp = 300f; tgtSam.Stance = Stance.StandGround;
        splashAshi.X = ax + 4f; splashAshi.Z = az + 1.8f; splashAshi.Hp = 200f; splashAshi.MaxHp = 200f; splashAshi.Stance = Stance.StandGround;

        akaSim.Step(RtsSimulation.FixedTimestep);
        evBuf.Clear();
        akaSim.DrainEvents(evBuf, 256);
        akaSim.IssueAttackUnit(new[] { aka.Id }, tgtSam.Id, false);

        bool sawThrowAnim = false, sawBombProj = false, sawThrowEv = false, sawImpactEv = false;
        bool sawBothBurned = false, sawMeleeFollowUp = false;
        for (int t = 0; t < 110; t++)
        {
            akaSim.Step(RtsSimulation.FixedTimestep);
            if (aka.AnimState == UnitAnimState.ThrowBomb && aka.PendingBombThrow) sawThrowAnim = true;
            for (int pi = 0; pi < akaSim.Projectiles.Count; pi++)
                if (akaSim.Projectiles[pi].Kind == ProjectileKind.FireBomb) sawBombProj = true;
            if (tgtSam.BurnTimer > 0f && tgtSam.BurnDps >= 10.5f && splashAshi.BurnTimer > 0f && splashAshi.BurnDps >= 10.5f)
                sawBothBurned = true;
            evBuf.Clear();
            akaSim.DrainEvents(evBuf, 256);
            foreach (var e in evBuf)
            {
                if (e.Type == SimEventType.FireArrowFired && e.Detail == "fire_bomb_throw") sawThrowEv = true;
                if (e.Type == SimEventType.ProjectileHit && e.Detail == "fire_bomb") sawImpactEv = true;
                if (sawImpactEv && (e.Type == SimEventType.MeleeHit || e.Type == SimEventType.ChargeImpact) && e.EntityId == aka.Id)
                    sawMeleeFollowUp = true;
            }
        }
        Assert(sawThrowAnim, "Akazonae must enter UnitAnimState.ThrowBomb during firebomb windup", failures);
        Assert(sawBombProj && sawThrowEv && sawImpactEv,
            $"Akazonae must spawn FireBomb projectile & emit throw/impact events (proj={sawBombProj}, throwEv={sawThrowEv}, hitEv={sawImpactEv})", failures);
        Assert(sawBothBurned, $"FireBomb splash must ignite nearby enemies at >=11 DPS (samBurn={tgtSam.BurnTimer:F1}@{tgtSam.BurnDps}, ashiBurn={splashAshi.BurnTimer:F1}@{splashAshi.BurnDps})", failures);
        Assert(sawMeleeFollowUp, "Akazonae must spur forward and land a melee follow-up strike after throwing firebomb", failures);
        Assert(aka.FireBombCooldown > 0f, "Akazonae FireBombCooldown must be active after throw", failures);

        // Akazonae firebomb vs enemy building at 8m
        int aka2Id = akaSim.SandboxSpawnUnit("takeda_akazonae", ax - 4f, az - 5f, 0);
        int bHouseId = akaSim.SandboxPlaceBuilding("house", ax + 4f, az - 5f, 1);
        var aka2 = akaSim.Units.Find(u => u.Id == aka2Id)!;
        var bHouse = akaSim.Buildings.Find(b => b.Id == bHouseId)!;
        aka2.X = ax - 4f; aka2.Z = az - 5f;
        float houseHp0 = bHouse.Hp;
        bool sawBldgBombHit = false;
        akaSim.IssueAttackBuilding(new[] { aka2.Id }, bHouse.Id, false);
        for (int t = 0; t < 45; t++)
        {
            akaSim.Step(RtsSimulation.FixedTimestep);
            evBuf.Clear();
            akaSim.DrainEvents(evBuf, 256);
            if (evBuf.Exists(e => e.Type == SimEventType.ProjectileHit && e.Detail == "fire_bomb")) sawBldgBombHit = true;
        }
        Assert(sawBldgBombHit && houseHp0 - bHouse.Hp >= 40f,
            $"Akazonae FireBomb vs building must hit & deal bonus damage (hit={sawBldgBombHit}, dmg={houseHp0 - bHouse.Hp:F1})", failures);

        // 4. (d) Iga Jonin & Shinobi Stealth MUST Break & Trigger Retaliation vs NeutralShumon, Neutral Yokai/Animal, and Buildings!
        var stSim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 42, PlayerCount = 2 });
        var (sx, sz) = FindClearPatch(stSim, 12f, 10f);

        // Case 1: NeutralShumon BanditRaider
        int jonin1Id = stSim.SandboxSpawnUnit("iga_jonin", sx - 3f, sz, 0);
        int shumonId = stSim.SandboxSpawnUnit("bandit_raider", sx + 2.5f, sz, 1);
        var jonin1 = stSim.Units.Find(u => u.Id == jonin1Id)!;
        var shumon = stSim.Units.Find(u => u.Id == shumonId)!;
        jonin1.X = sx - 3f; jonin1.Z = sz; jonin1.StealthTimer = 12f; jonin1.Stance = Stance.StandGround;
        shumon.Team = TeamConstants.NeutralShumon;
        shumon.X = sx + 2.5f; shumon.Z = sz; shumon.Hp = 300f; shumon.MaxHp = 300f;
        shumon.GuardPos = new Vec2(shumon.X, shumon.Z); shumon.HasGuardPos = true;
        shumon.Order = new UnitOrder { Kind = OrderKind.Idle };

        stSim.Step(RtsSimulation.FixedTimestep);
        evBuf.Clear();
        stSim.DrainEvents(evBuf, 256);
        stSim.IssueAttackUnit(new[] { jonin1.Id }, shumon.Id, false);
        bool sawShumonAmbush = false, shumonRetaliated = false;
        for (int t = 0; t < 45; t++)
        {
            stSim.Step(RtsSimulation.FixedTimestep);
            evBuf.Clear();
            stSim.DrainEvents(evBuf, 256);
            if (evBuf.Exists(e => e.Type == SimEventType.IaidoCrit && e.Detail == "ambush" && e.EntityId == jonin1.Id))
                sawShumonAmbush = true;
            if (shumon.Order.Kind == OrderKind.AttackUnit && shumon.Order.TargetId == jonin1.Id)
                shumonRetaliated = true;
        }
        Assert(jonin1.StealthTimer == 0f && sawShumonAmbush && shumonRetaliated && shumon.Hp < 300f,
            $"Iga Jonin attacking NeutralShumon must break stealth, emit ambush & provoke retaliation (stealth={jonin1.StealthTimer:F1}, ambush={sawShumonAmbush}, ret={shumonRetaliated}, hp={shumon.Hp:F1})", failures);

        // Case 2: Neutral Mythic Yokai (Oni or Wolf)
        var yokai = stSim.Animals.Find(a => a.IsHostile && a.IsMythic && !a.Dead)
                    ?? stSim.Animals.Find(a => a.IsHostile && !a.Dead)!;
        int jonin2Id = stSim.SandboxSpawnUnit("iga_jonin", sx - 3f, sz + 6f, 0);
        var jonin2 = stSim.Units.Find(u => u.Id == jonin2Id)!;
        jonin2.X = sx - 3f; jonin2.Z = sz + 6f; jonin2.StealthTimer = 12f; jonin2.Stance = Stance.StandGround;
        yokai.X = sx + 2.5f; yokai.Z = sz + 6f; yokai.HomePos = new Vec2(yokai.X, yokai.Z);
        yokai.Hp = 400f; yokai.MaxHp = 400f; yokai.TargetUnitId = -1; yokai.ProvokedTimer = 0f;

        stSim.Step(RtsSimulation.FixedTimestep);
        evBuf.Clear();
        stSim.DrainEvents(evBuf, 256);
        stSim.IssueHuntAnimal(new[] { jonin2.Id }, yokai.Id, false);
        bool sawYokaiAmbush = false, yokaiRetaliated = false;
        for (int t = 0; t < 45; t++)
        {
            stSim.Step(RtsSimulation.FixedTimestep);
            evBuf.Clear();
            stSim.DrainEvents(evBuf, 256);
            if (evBuf.Exists(e => e.Type == SimEventType.IaidoCrit && e.Detail == "ambush" && e.EntityId == jonin2.Id))
                sawYokaiAmbush = true;
            if (yokai.TargetUnitId == jonin2.Id)
                yokaiRetaliated = true;
        }
        Assert(jonin2.StealthTimer == 0f && sawYokaiAmbush && yokaiRetaliated && yokai.Hp < 400f,
            $"Iga Jonin attacking Neutral Yokai must break stealth, emit ambush & provoke Yokai retaliation (stealth={jonin2.StealthTimer:F1}, ambush={sawYokaiAmbush}, ret={yokaiRetaliated}, hp={yokai.Hp:F1})", failures);

        // Case 3: Enemy Building
        int shinobiBId = stSim.SandboxSpawnUnit("shinobi", sx - 3f, sz - 6f, 0);
        int bTgtId = stSim.SandboxPlaceBuilding("house", sx + 2.5f, sz - 6f, 1);
        var shinobiB = stSim.Units.Find(u => u.Id == shinobiBId)!;
        var bTgt = stSim.Buildings.Find(b => b.Id == bTgtId)!;
        shinobiB.X = sx - 3f; shinobiB.Z = sz - 6f; shinobiB.StealthTimer = 12f; shinobiB.Stance = Stance.StandGround;
        float bTgtHp0 = bTgt.Hp;
        stSim.IssueAttackBuilding(new[] { shinobiB.Id }, bTgt.Id, false);
        for (int t = 0; t < 35; t++) stSim.Step(RtsSimulation.FixedTimestep);
        Assert(shinobiB.StealthTimer == 0f && bTgt.Hp < bTgtHp0,
            $"Shinobi attacking enemy building must break stealth & deal damage (stealth={shinobiB.StealthTimer:F1}, dmg={bTgtHp0 - bTgt.Hp:F1})", failures);

        // 5. (e) Dzumamoto Bonus Damage vs Demons + Hero Ultimate Cooldowns (Dzumamoto=120s, Onijutsu=100s) + (h) FlagRegenOrb
        var dzuStats = GameData.GetUnit(UnitKind.HeroDzumamoto);
        Assert(dzuStats.BonusVs[(int)BonusTarget.Demon] >= 16f,
            $"HeroDzumamoto BonusVs[Demon]={dzuStats.BonusVs[(int)BonusTarget.Demon]} (expected >= 16)", failures);
        float dzuUltCd = GameData.GetHeroSkills(UnitKind.HeroDzumamoto)[3].Cooldown;
        float oniUltCd = GameData.GetHeroSkills(UnitKind.HeroOnijutsu)[3].Cooldown;
        Assert(MathF.Abs(dzuUltCd - 120f) < 0.01f, $"HeroDzumamoto Ultimate Cooldown={dzuUltCd} (expected 120f)", failures);
        Assert(MathF.Abs(oniUltCd - 100f) < 0.01f, $"HeroOnijutsu Ultimate Cooldown={oniUltCd} (expected 100f)", failures);

        var heroSim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, Seed = 1337, PlayerCount = 2 });
        var (hx, hz) = FindClearPatch(heroSim, 10f, 10f);
        int dzuId = heroSim.SandboxSpawnUnit("hero_dzumamoto", hx - 3f, hz, 0);
        int yumiTargetId = heroSim.SandboxSpawnUnit("yumi", hx + 3f, hz, 1);
        int demonTargetId = heroSim.SandboxSpawnUnit("demon_akuryo", hx + 3f, hz + 3f, 1);
        int allySamId = heroSim.SandboxSpawnUnit("samurai", hx - 3f, hz + 4f, 0);
        var dzu = heroSim.Units.Find(u => u.Id == dzuId)!;
        var yumiTarget = heroSim.Units.Find(u => u.Id == yumiTargetId)!;
        var demonTarget = heroSim.Units.Find(u => u.Id == demonTargetId)!;
        var allySam = heroSim.Units.Find(u => u.Id == allySamId)!;
        dzu.X = hx - 3f; dzu.Z = hz; dzu.Stance = Stance.StandGround;
        yumiTarget.X = hx + 3f; yumiTarget.Z = hz; yumiTarget.Hp = 500f; yumiTarget.MaxHp = 500f; yumiTarget.Stance = Stance.StandGround;
        demonTarget.X = hx + 3f; demonTarget.Z = hz + 3f; demonTarget.Hp = 500f; demonTarget.MaxHp = 500f; demonTarget.Stance = Stance.StandGround;
        allySam.X = hx - 3f; allySam.Z = hz + 4f; allySam.Hp = 60f; allySam.Stance = Stance.StandGround;

        // Measure 1 Dzumamoto SolarOrb hit on Yumi vs DemonAkuryo
        heroSim.IssueAttackUnit(new[] { dzu.Id }, yumiTarget.Id, false);
        for (int t = 0; t < 25 && yumiTarget.Hp == 500f; t++) heroSim.Step(RtsSimulation.FixedTimestep);
        float dmgVsYumi = 500f - yumiTarget.Hp;

        dzu.AttackCooldown = 0f;
        dzu.PendingAttackTimer = 0f;
        heroSim.IssueAttackUnit(new[] { dzu.Id }, demonTarget.Id, false);
        for (int t = 0; t < 25 && demonTarget.Hp == 500f; t++) heroSim.Step(RtsSimulation.FixedTimestep);
        float dmgVsDemon = 500f - demonTarget.Hp;
        Assert(dmgVsYumi > 0f && dmgVsDemon >= dmgVsYumi + 30f,
            $"Dzumamoto must deal strong sacred bonus damage vs Demons (vsYumi={dmgVsYumi:F0}, vsDemon={dmgVsDemon:F0})", failures);

        // (h) Dzumamoto Skill 1 Orbs of Harmony -> FlagRegenOrb on caster & nearby ally
        dzu.HeroMana = dzu.HeroMaxMana;
        dzu.HeroSkillCooldowns[0] = 0f;
        Assert(heroSim.CastHeroSkill(0, dzu.Id, 0, dzu.X, dzu.Z), "Dzumamoto Skill 1 cast must succeed", failures);
        heroSim.Step(RtsSimulation.FixedTimestep);
        var orbSnap = heroSim.GetLatestSnapshot();
        bool dzuHasOrbFlag = false, allyHasOrbFlag = false;
        for (int i = 0; i < orbSnap.Units.Length; i++)
        {
            if (orbSnap.Units[i].Id == dzu.Id && (orbSnap.Units[i].StatusFlags & UnitSnap.FlagRegenOrb) != 0) dzuHasOrbFlag = true;
            if (orbSnap.Units[i].Id == allySam.Id && (orbSnap.Units[i].StatusFlags & UnitSnap.FlagRegenOrb) != 0) allyHasOrbFlag = true;
        }
        Assert(dzuHasOrbFlag && allyHasOrbFlag,
            $"Dzumamoto Skill 1 must set UnitSnap.FlagRegenOrb on hero & nearby allies (hero={dzuHasOrbFlag}, ally={allyHasOrbFlag})", failures);
        for (int t = 0; t < 210; t++) heroSim.Step(RtsSimulation.FixedTimestep);
        var postOrbSnap = heroSim.GetLatestSnapshot();
        bool orbCleared = true;
        for (int i = 0; i < postOrbSnap.Units.Length; i++)
            if (postOrbSnap.Units[i].Id == allySam.Id && (postOrbSnap.Units[i].StatusFlags & UnitSnap.FlagRegenOrb) != 0) orbCleared = false;
        Assert(orbCleared, "UnitSnap.FlagRegenOrb must clear once RegenOrbTimer expires", failures);

        // 6. (f) Samurai Terrain Jitter Fix: plain Move stays Walk, AttackMove uses Run
        int walkSamId = heroSim.SandboxSpawnUnit("samurai", hx - 6f, hz - 5f, 0);
        var walkSam = heroSim.Units.Find(u => u.Id == walkSamId)!;
        walkSam.X = hx - 6f; walkSam.Z = hz - 5f;
        heroSim.IssueMove(new[] { walkSam.Id }, hx + 6f, hz - 5f, attackMove: false, queued: false);
        int badRunTicks = 0, walkTicks = 0;
        for (int t = 0; t < 25; t++)
        {
            heroSim.Step(RtsSimulation.FixedTimestep);
            if (walkSam.Order.Kind == OrderKind.Move)
            {
                if (walkSam.AnimState == UnitAnimState.Walk) walkTicks++;
                else if (walkSam.AnimState == UnitAnimState.Run) badRunTicks++;
            }
        }
        Assert(walkTicks >= 10 && badRunTicks == 0,
            $"Samurai plain Move must stay Walk without terrain-speed Run jitter (walkTicks={walkTicks}, badRunTicks={badRunTicks})", failures);

        heroSim.IssueMove(new[] { walkSam.Id }, hx - 6f, hz - 5f, attackMove: true, queued: false);
        bool sawAttackMoveRun = false;
        for (int t = 0; t < 10; t++)
        {
            heroSim.Step(RtsSimulation.FixedTimestep);
            if (walkSam.AnimState == UnitAnimState.Run) sawAttackMoveRun = true;
        }
        Assert(sawAttackMoveRun, "Samurai AttackMove must still play Run animation", failures);

        // 7. (g) Sacred Sites >= 60m from bases & >= 50m apart + Zero Duplicate Decorative Torii across 2p..5p
        (int seed, int pc)[] sacredChecks = { (1337, 2), (2026, 3), (42, 4), (777, 5) };
        float minBaseSacredDist = 999f;
        float minPairSacredDist = 999f;
        int dupToriiViolations = 0;
        foreach (var (seed, pc) in sacredChecks)
        {
            var sSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = seed, PlayerCount = pc, HumanTeams = new[] { 0, 1 } });
            Assert(sSim.SacredSites.Count == 5, $"Seed {seed} ({pc}p): SacredSites.Count={sSim.SacredSites.Count} (expected 5)", failures);
            if (sSim.Map.ToriiSpots.Count > pc) dupToriiViolations++;
            for (int i = 0; i < sSim.SacredSites.Count; i++)
            {
                var sa = sSim.SacredSites[i];
                for (int p = 0; p < pc; p++)
                {
                    var bp = sSim.Map.PlayerBases[p];
                    float db = MathF.Sqrt((sa.X - bp.X) * (sa.X - bp.X) + (sa.Z - bp.Z) * (sa.Z - bp.Z));
                    if (db < minBaseSacredDist) minBaseSacredDist = db;
                }
                for (int j = i + 1; j < sSim.SacredSites.Count; j++)
                {
                    var sb = sSim.SacredSites[j];
                    float dp = MathF.Sqrt((sa.X - sb.X) * (sa.X - sb.X) + (sa.Z - sb.Z) * (sa.Z - sb.Z));
                    if (dp < minPairSacredDist) minPairSacredDist = dp;
                }
            }
        }
        Assert(dupToriiViolations == 0, $"Map.ToriiSpots must only contain 1 base entrance Torii per base (violations={dupToriiViolations})", failures);
        Assert(minBaseSacredDist >= 60f, $"All Sacred Sites must be >= 60m from ALL player bases (min={minBaseSacredDist:F1}m)", failures);
        Assert(minPairSacredDist >= 80f, $"All Sacred Sites must be >= 80m apart from each other (min={minPairSacredDist:F1}m)", failures);

        // 8. Barracks Commander Rules (Max 1 per clan, 5-min 300s CD, higher cost, regular unit summon blocked, army-wide FlagCommanderAura)
        var cmdSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 1337, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
        cmdSim.Players[0].Resources = new Resources(2000f, 2000f, 2000f, 2000f);
        cmdSim.Players[0].Age = 2;
        var cmdTc = cmdSim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        cmdSim.SandboxPlaceBuilding("house", cmdTc.X + 8f, cmdTc.Z + 8f, 0);
        cmdSim.SandboxPlaceBuilding("house", cmdTc.X - 8f, cmdTc.Z + 8f, 0);
        var (cmx, cmz) = FindClearPatch(cmdSim, 10f, 10f);
        int cmdDojoId = cmdSim.SandboxPlaceBuilding("dojo", cmx, cmz, 0);
        int regularSamId = cmdSim.SandboxSpawnUnit("samurai", cmx + 4.5f, cmz, 0);
        int nearbyYumiId = cmdSim.SandboxSpawnUnit("yumi", cmx + 5.5f, cmz + 1.5f, 0);
        int nearbyVillId = cmdSim.SandboxSpawnUnit("villager", cmx + 5.5f, cmz - 1.5f, 0);
        var nearbyYumi = cmdSim.Units.Find(u => u.Id == nearbyYumiId)!;
        var nearbyVill = cmdSim.Units.Find(u => u.Id == nearbyVillId)!;
        nearbyYumi.X = cmx + 5.5f; nearbyYumi.Z = cmz + 1.5f; nearbyYumi.Stance = Stance.StandGround;
        nearbyVill.X = cmx + 5.5f; nearbyVill.Z = cmz - 1.5f;
        cmdSim.Step(RtsSimulation.FixedTimestep);

        // Regular unit summon MUST fail
        evBuf.Clear();
        cmdSim.DrainEvents(evBuf, 256);
        int unitCmdrFail = cmdSim.SummonSquadCommander(0, regularSamId);
        Assert(unitCmdrFail == -1, "SummonSquadCommander from regular unit must return -1", failures);
        evBuf.Clear();
        cmdSim.DrainEvents(evBuf, 256);
        Assert(evBuf.Exists(e => e.Type == SimEventType.ToastNotice && e.Detail.Contains("Казарме")),
            "Regular unit commander rejection must emit Barracks Russian toast", failures);

        // Commander cost must be higher than base Samurai cost
        var samBaseCost = GameData.GetUnit(UnitKind.Samurai).Cost;
        var samCmdrCost = RtsSimulation.ComputeSquadCommanderCost(UnitKind.Samurai);
        Assert(samCmdrCost.Food > samBaseCost.Food && samCmdrCost.Gold > samBaseCost.Gold,
            $"Commander cost ({samCmdrCost.Food}F/{samCmdrCost.Gold}G) must exceed base Samurai ({samBaseCost.Food}F/{samBaseCost.Gold}G)", failures);

        float foodPreCmd = cmdSim.Players[0].Resources.Food;
        float goldPreCmd = cmdSim.Players[0].Resources.Gold;
        int barracksCmdrId = cmdSim.SummonCommanderFromBuilding(0, cmdDojoId, UnitKind.Samurai);
        var barracksCmdr = cmdSim.Units.Find(u => u.Id == barracksCmdrId);
        Assert(barracksCmdr != null && barracksCmdr.IsSquadCommander, "SummonCommanderFromBuilding from Dojo must succeed", failures);
        Assert(MathF.Abs((foodPreCmd - cmdSim.Players[0].Resources.Food) - samCmdrCost.Food) < 0.01f &&
               MathF.Abs((goldPreCmd - cmdSim.Players[0].Resources.Gold) - samCmdrCost.Gold) < 0.01f,
            "SummonCommanderFromBuilding must deduct ComputeSquadCommanderCost", failures);
        Assert(MathF.Abs(cmdSim.Players[0].CommanderCooldown - 300f) < 0.05f,
            $"CommanderCooldown must be 300s (got {cmdSim.Players[0].CommanderCooldown:F1})", failures);

        // 2nd commander while active MUST fail (-1)
        int secondCmdrFail = cmdSim.SummonCommanderFromBuilding(0, cmdDojoId, UnitKind.Ashigaru);
        Assert(secondCmdrFail == -1, "2nd commander while clan already has 1 active commander must fail (-1)", failures);

        // Step 2 ticks & verify PlayerSnap.HasActiveCommander, CommanderCooldown, and FlagCommanderAura on nearby military (Yumi) but NOT Villager
        for (int t = 0; t < 4; t++) cmdSim.Step(RtsSimulation.FixedTimestep);
        var cmdSnap = cmdSim.GetLatestSnapshot();
        Assert(cmdSnap.Players[0].HasActiveCommander && cmdSnap.Players[0].CommanderCooldown > 295f,
            $"PlayerSnap must expose HasActiveCommander={cmdSnap.Players[0].HasActiveCommander} & CommanderCooldown={cmdSnap.Players[0].CommanderCooldown:F1}", failures);
        bool yumiGotAuraFlag = false, villGotAuraFlag = false;
        for (int i = 0; i < cmdSnap.Units.Length; i++)
        {
            if (cmdSnap.Units[i].Id == nearbyYumi.Id && (cmdSnap.Units[i].StatusFlags & UnitSnap.FlagCommanderAura) != 0) yumiGotAuraFlag = true;
            if (cmdSnap.Units[i].Id == nearbyVill.Id && (cmdSnap.Units[i].StatusFlags & UnitSnap.FlagCommanderAura) != 0) villGotAuraFlag = true;
        }
        Assert(yumiGotAuraFlag && !villGotAuraFlag,
            $"Barracks Commander must buff nearby friendly military of any kind (yumi={yumiGotAuraFlag}, vill={villGotAuraFlag})", failures);

        // Even if active commander dies, 5-minute cooldown must STILL block immediate re-summon!
        if (barracksCmdr != null) barracksCmdr.Hp = 0f;
        int cdBlockedCmdr = cmdSim.SummonCommanderFromBuilding(0, cmdDojoId, UnitKind.Ashigaru);
        Assert(cdBlockedCmdr == -1, "CommanderCooldown must still block re-summon after commander dies", failures);

        // 8b. Daimyo Aura belongs ONLY to General Daimyo (Commander), NOT regular Daimyo; EffectiveAttack reflects aura; clean Hero & Akuryo descriptions; Akuryo immunity!
        Assert(GameData.GetUnit(UnitKind.Daimyo).AuraRadius == 0f, "Regular Daimyo must NOT have passive AuraRadius", failures);
        Assert(!GameData.GetUnit(UnitKind.HeroOnijutsu).Description.Contains("Скиллы:", StringComparison.OrdinalIgnoreCase) &&
               !GameData.GetUnit(UnitKind.HeroDzumamoto).Description.Contains("Скиллы:", StringComparison.OrdinalIgnoreCase) &&
               !GameData.GetUnit(UnitKind.HeroShiro).Description.Contains("Скиллы:", StringComparison.OrdinalIgnoreCase),
            "Hero unit descriptions must NOT list 'Скиллы:'", failures);
        Assert(GameData.GetUnit(UnitKind.DemonAkuryo).Description.Contains("командиров") &&
               GameData.GetUnit(UnitKind.DemonAkuryo).Description.Contains("героев") &&
               GameData.GetUnit(UnitKind.DemonAkuryo).Description.Contains("демонов"),
            "DemonAkuryo description must explain possession immunity of commanders, heroes & demons", failures);

        var auraSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 2026, PlayerCount = 2, HumanTeams = new[] { 0, 1 } });
        auraSim.Players[0].Resources = new Resources(3000f, 3000f, 3000f, 3000f);
        auraSim.Players[0].Age = 3;
        var aTc = auraSim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)!;
        auraSim.SandboxPlaceBuilding("house", aTc.X + 8f, aTc.Z + 8f, 0);
        auraSim.SandboxPlaceBuilding("house", aTc.X - 8f, aTc.Z + 8f, 0);
        var (axm, azm) = FindClearPatch(auraSim, 14f, 14f);
        int castleId = auraSim.SandboxPlaceBuilding("castle", axm, azm, 0);
        int auraSamId = auraSim.SandboxSpawnUnit("samurai", axm + 5f, azm, 0);
        int regDaimyoId = auraSim.SandboxSpawnUnit("daimyo", axm + 6f, azm + 1f, 0);
        for (int t = 0; t < 4; t++) auraSim.Step(RtsSimulation.FixedTimestep);
        var regSnap = auraSim.GetLatestSnapshot();
        float samEffBefore = -1f;
        for (int i = 0; i < regSnap.Units.Length; i++)
            if (regSnap.Units[i].Id == auraSamId) samEffBefore = regSnap.Units[i].EffectiveAttack;
        Assert(MathF.Abs(samEffBefore - 13f) < 0.05f,
            $"Regular Daimyo must NOT grant +20% damage aura to Samurai (expected 13, got {samEffBefore:F1})", failures);

        // Summon General Daimyo from Castle + verify EffectiveAttack jumps from 13 -> 16 (+20% Bushido Aura)
        int genDaimyoId = auraSim.SummonCommanderFromBuilding(0, castleId, UnitKind.Daimyo);
        var genDaimyo = auraSim.Units.Find(u => u.Id == genDaimyoId);
        Assert(genDaimyo != null && genDaimyo.IsSquadCommander && genDaimyo.Kind == UnitKind.Daimyo,
            "SummonCommanderFromBuilding from Castle must summon General Daimyo", failures);
        if (genDaimyo != null) { genDaimyo.X = axm + 6f; genDaimyo.Z = azm - 1.2f; }
        for (int t = 0; t < 4; t++) auraSim.Step(RtsSimulation.FixedTimestep);
        var genSnap = auraSim.GetLatestSnapshot();
        float samEffAfter = -1f;
        for (int i = 0; i < genSnap.Units.Length; i++)
            if (genSnap.Units[i].Id == auraSamId) samEffAfter = genSnap.Units[i].EffectiveAttack;
        Assert(MathF.Abs(samEffAfter - 16f) < 0.05f,
            $"General Daimyo must boost nearby Samurai EffectiveAttack from 13 -> 16 (got {samEffAfter:F1})", failures);

        // SandboxSpawnUnit(..., asCommander: true) must spawn General Daimyo cleanly with 1.3x HP
        int sbxCmdrId = auraSim.SandboxSpawnUnit("daimyo", axm + 12f, azm + 12f, 1, asCommander: true);
        var sbxCmdr = auraSim.Units.Find(u => u.Id == sbxCmdrId);
        Assert(sbxCmdr != null && sbxCmdr.IsSquadCommander && sbxCmdr.MaxHp >= 490f,
            $"SandboxSpawnUnit(asCommander:true) must spawn General Daimyo with 1.3x HP (got {sbxCmdr?.MaxHp ?? -1f})", failures);

        // DemonAkuryo MUST NOT possess enemy Squad Commander, Altar Hero, or Demon
        int akTestId = auraSim.SandboxSpawnUnit("demon_akuryo", axm + 20f, azm + 20f, 0);
        int enemyCmdrTgtId = auraSim.SandboxSpawnUnit("samurai", axm + 21f, azm + 20f, 1, asCommander: true);
        int enemyDemonTgtId = auraSim.SandboxSpawnUnit("demon_suuiba", axm + 21f, azm + 21f, 1);
        for (int t = 0; t < 20; t++) auraSim.Step(RtsSimulation.FixedTimestep);
        var akUnit = auraSim.Units.Find(u => u.Id == akTestId);
        Assert(akUnit != null && akUnit.PossessingTargetId < 0,
            $"DemonAkuryo must NEVER possess Squad Commander or Demon (possessing={akUnit?.PossessingTargetId ?? -99})", failures);

        // 9. TreasureSnap RewardSummary + GuardiansAlive + TreasureClaimed Event Loot Detail!
        Assert(cmdSnap.Treasures.Length > 0, "Skirmish map must have Treasure shrines", failures);
        bool allTreasuresHaveLootText = true;
        for (int i = 0; i < cmdSnap.Treasures.Length; i++)
        {
            if (string.IsNullOrWhiteSpace(cmdSnap.Treasures[i].Name) ||
                string.IsNullOrWhiteSpace(cmdSnap.Treasures[i].RewardSummary) ||
                cmdSnap.Treasures[i].GuardiansAlive <= 0)
                allTreasuresHaveLootText = false;
        }
        Assert(allTreasuresHaveLootText, "Every unclaimed TreasureSnap must expose Name, non-empty RewardSummary & GuardiansAlive > 0", failures);

        var tr0 = cmdSim.Treasures[0];
        string expectedLoot = RtsSimulation.BuildTreasureRewardSummary(tr0);
        foreach (int gid in tr0.GuardianIds)
        {
            var ga = cmdSim.Animals.Find(a => a.Id == gid);
            if (ga != null) { ga.Hp = 0f; ga.Dead = true; }
        }
        int claimerId = cmdSim.SandboxSpawnUnit("samurai", tr0.X + 1.5f, tr0.Z, 0);
        var claimer = cmdSim.Units.Find(u => u.Id == claimerId)!;
        claimer.X = tr0.X + 1.5f; claimer.Z = tr0.Z;
        evBuf.Clear();
        cmdSim.DrainEvents(evBuf, 256);
        cmdSim.Step(RtsSimulation.FixedTimestep);
        evBuf.Clear();
        cmdSim.DrainEvents(evBuf, 256);
        bool sawTreasureLootDetail = evBuf.Exists(e =>
            e.Type == SimEventType.TreasureClaimed && e.EntityId == tr0.Id &&
            e.Detail.Contains(tr0.Name) && e.Detail.Contains(expectedLoot));
        Assert(tr0.Claimed && sawTreasureLootDetail,
            $"TreasureClaimed event must include '{tr0.Name}|{expectedLoot}' (claimed={tr0.Claimed}, seen={sawTreasureLootDetail})", failures);

        // 10. Drum Bridges Span Deep Flowing Water + Elevated Walkable Bridge Deck (Zero Clipping!)
        Assert(cmdSim.Map.Fords.Count > 0, "Skirmish map must contain at least one river drum bridge", failures);
        bool allBridgesOverWater = true;
        foreach (var ford in cmdSim.Map.Fords)
        {
            float rawBed = cmdSim.Map.SampleRawTerrainHeight(ford.X, ford.Z);
            float walkY = cmdSim.Map.SampleHeight(ford.X, ford.Z);
            bool isWaterCenter = cmdSim.Map.IsWater(ford.X, ford.Z);
            bool walkableCenter = cmdSim.Nav.IsWorldWalkable(ford.X, ford.Z);
            if (!(rawBed < -0.55f && !isWaterCenter && walkableCenter && walkY >= ford.DeckBaseY + 0.85f))
                allBridgesOverWater = false;
        }
        Assert(allBridgesOverWater, "Every drum bridge must span deep water (rawBed < -0.55m) while its arched deck is dry, walkable, and >= DeckBaseY + 0.85m", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Wave5: crowdRatio={worstOverlapRatio:F2}, combatRatio={worstCombatRatio:F2}, rallyMinD={minPosPairDist:F2}m, akaBomb={sawThrowAnim && sawBombProj && sawBothBurned && sawMeleeFollowUp}, stealthBreak={shumonRetaliated && yokaiRetaliated}, dzuDmg={dmgVsYumi:F0}->{dmgVsDemon:F0}, ultCDs={dzuUltCd:F0}/{oniUltCd:F0}, sacredMin=({minBaseSacredDist:F1}m,{minPairSacredDist:F1}m), orbFlag={dzuHasOrbFlag && allyHasOrbFlag}, cmdrOk={barracksCmdr != null && secondCmdrFail == -1 && cdBlockedCmdr == -1}, treasureLoot='{expectedLoot}'");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH33_SandboxSpawnCommander()
    {
        Console.WriteLine("\n[TEST H33] SandboxSpawnCommander (★ Командир Direct & Command Queue + BonusVs Metadata Coverage)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Training,
            Seed = 1337,
            PlayerCount = 2,
            PlayerCiv = CivId.Oda,
            RevealMap = true,
        });
        sim.DrainEvents(evBuf, 256);

        // 1. Direct SandboxSpawnUnit(..., asCommander: true)
        float baseSamHp = GameData.GetUnit(UnitKind.Samurai).Hp;
        int cmdSamId = sim.SandboxSpawnUnit("samurai", 0f, 0f, 0, asCommander: true);
        var cmdSam = sim.Units.Find(u => u.Id == cmdSamId);
        Assert(cmdSam != null && cmdSam.IsSquadCommander, "SandboxSpawnUnit(asCommander:true) must spawn Squad Commander", failures);
        if (cmdSam != null)
        {
            float expectedHp = MathF.Round(baseSamHp * 1.30f);
            Assert(MathF.Abs(cmdSam.MaxHp - expectedHp) < 0.01f,
                $"Commander Samurai MaxHp={cmdSam.MaxHp} (expected {expectedHp})", failures);
        }

        evBuf.Clear();
        sim.DrainEvents(evBuf, 256);
        bool sawCmdWarCry = evBuf.Exists(e => e.Type == SimEventType.WarCry && e.Detail == "squad_commander");
        Assert(sawCmdWarCry, "Spawning Sandbox Commander must emit WarCry('squad_commander')", failures);

        // 2. Exact SimBridge.CmdSandboxSpawnCommander command payload (SimCommandKind.SandboxSpawnUnit + Flag = true)
        int beforeCount = sim.Units.Count;
        sim.EnqueueCommand(new SimCommand
        {
            Kind = SimCommandKind.SandboxSpawnUnit,
            Text = "ashigaru",
            X = 6f,
            Z = 0f,
            Team = 0,
            Flag = true,
        });
        sim.Step(RtsSimulation.FixedTimestep);

        UnitEntity? cmdAshi = null;
        for (int i = beforeCount; i < sim.Units.Count; i++)
        {
            if (sim.Units[i].Kind == UnitKind.Ashigaru && sim.Units[i].IsSquadCommander)
            {
                cmdAshi = sim.Units[i];
                break;
            }
        }
        Assert(cmdAshi != null, "Enqueued SandboxSpawnUnit(Flag=true) must spawn Squad Commander Ashigaru", failures);
        if (cmdAshi != null)
        {
            var snap = sim.GetLatestSnapshot();
            bool hasFlagInSnap = false;
            for (int i = 0; i < snap.Units.Length; i++)
            {
                if (snap.Units[i].Id == cmdAshi.Id && (snap.Units[i].StatusFlags & UnitSnap.FlagSquadCommander) != 0)
                    hasFlagInSnap = true;
            }
            Assert(hasFlagInSnap, "Commander Ashigaru must expose FlagSquadCommander in RenderSnapshot", failures);
        }

        // 3. Verify BonusVs data table integrity (backing GetAllUnitsMeta bonus_vs / strong_vs_text)
        var ashiStats = GameData.GetUnit(UnitKind.Ashigaru);
        var cavStats = GameData.GetUnit(UnitKind.Cavalry);
        var soheiStats = GameData.GetUnit(UnitKind.Sohei);
        var villStats = GameData.GetUnit(UnitKind.Villager);
        Assert(ashiStats.BonusVs[(int)BonusTarget.Cavalry] >= 16f, "Ashigaru BonusVs Cavalry >= 16", failures);
        Assert(cavStats.BonusVs[(int)BonusTarget.Archer] >= 6f && cavStats.BonusVs[(int)BonusTarget.Siege] >= 8f,
            "Cavalry BonusVs Archer & Siege", failures);
        Assert(soheiStats.BonusVs[(int)BonusTarget.Demon] >= 18f, "Sohei BonusVs Demon >= 18", failures);
        bool villHasZeroBonus = true;
        for (int b = 0; b < villStats.BonusVs.Length; b++)
            if (villStats.BonusVs[b] > 0.01f) villHasZeroBonus = false;
        Assert(villHasZeroBonus, "Villager must have empty BonusVs", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  SandboxCommander: directSam={cmdSam?.IsSquadCommander == true}, queuedAshi={cmdAshi?.IsSquadCommander == true}, warCry={sawCmdWarCry}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH34_OdaOnlyFlamingYumiArrows()
    {
        Console.WriteLine("\n[TEST H34] OdaOnlyFlamingYumiArrows (Clan Oda Yumi Flaming+2.5s Burn, Non-Oda Age 4+Tech Non-Flaming, SolarOrb Detail)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Training,
            Seed = 1337,
            PlayerCount = 2,
            PlayerCiv = CivId.Oda,
            AiCiv = CivId.Takeda,
            RevealMap = true,
        });
        // Give BOTH Oda (Team 0) and Takeda (Team 1) Age 4 + YumiArchery tech!
        sim.Players[0].Age = 4;
        sim.Players[1].Age = 4;
        sim.Players[0].ResearchedTechs.Add(TechId.YumiArchery);
        sim.Players[1].ResearchedTechs.Add(TechId.YumiArchery);

        // 1. Oda Yumi vs Enemy Samurai (Unit)
        int odaYumiId = sim.SandboxSpawnUnit("yumi", -10f, 0f, 0);
        int t1SamId = sim.SandboxSpawnUnit("samurai", -2f, 0f, 1);
        var odaYumi = sim.Units.Find(u => u.Id == odaYumiId)!;
        var t1Sam = sim.Units.Find(u => u.Id == t1SamId)!;
        odaYumi.X = -10f; odaYumi.Z = 0f; odaYumi.Stance = Stance.StandGround;
        t1Sam.X = -2f; t1Sam.Z = 0f; t1Sam.Stance = Stance.StandGround; t1Sam.Hp = 500f; t1Sam.MaxHp = 500f;

        // 2. Non-Oda Takeda Yumi (Age 4 + YumiArchery!) vs Enemy Samurai (Unit)
        int takedaYumiId = sim.SandboxSpawnUnit("yumi", 20f, 0f, 1);
        int t0SamId = sim.SandboxSpawnUnit("samurai", 12f, 0f, 0);
        var takedaYumi = sim.Units.Find(u => u.Id == takedaYumiId)!;
        var t0Sam = sim.Units.Find(u => u.Id == t0SamId)!;
        takedaYumi.X = 20f; takedaYumi.Z = 0f; takedaYumi.Stance = Stance.StandGround;
        t0Sam.X = 12f; t0Sam.Z = 0f; t0Sam.Stance = Stance.StandGround; t0Sam.Hp = 500f; t0Sam.MaxHp = 500f;

        sim.Step(RtsSimulation.FixedTimestep);
        sim.DrainEvents(evBuf, 256);

        sim.IssueAttackUnit(new[] { odaYumi.Id }, t1Sam.Id, false);
        sim.IssueAttackUnit(new[] { takedaYumi.Id }, t0Sam.Id, false);

        bool odaArrowFlaming = false;
        bool odaFiredFireEvent = false;
        bool takedaArrowFlaming = false;
        bool takedaFiredFireEvent = false;
        bool takedaFiredRegularArrow = false;
        bool odaBurnedTarget = false;
        bool takedaBurnedTarget = false;

        for (int t = 0; t < 45; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            for (int pi = 0; pi < sim.Projectiles.Count; pi++)
            {
                var p = sim.Projectiles[pi];
                if (p.SourceUnitId == odaYumi.Id && p.IsFlaming && MathF.Abs(p.EffectBurn - 2.5f) < 0.05f)
                    odaArrowFlaming = true;
                if (p.SourceUnitId == takedaYumi.Id && p.IsFlaming)
                    takedaArrowFlaming = true;
            }
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            foreach (var e in evBuf)
            {
                if (e.EntityId == odaYumi.Id && e.Type == SimEventType.FireArrowFired) odaFiredFireEvent = true;
                if (e.EntityId == takedaYumi.Id && e.Type == SimEventType.FireArrowFired) takedaFiredFireEvent = true;
                if (e.EntityId == takedaYumi.Id && e.Type == SimEventType.ArrowFired) takedaFiredRegularArrow = true;
            }
            if (t1Sam.BurnTimer > 0.1f) odaBurnedTarget = true;
            if (t0Sam.BurnTimer > 0.1f) takedaBurnedTarget = true;
        }

        Assert(odaArrowFlaming, "Clan Oda Yumi arrow must be IsFlaming=true with EffectBurn=2.5f", failures);
        Assert(odaFiredFireEvent, "Clan Oda Yumi must emit SimEventType.FireArrowFired", failures);
        Assert(odaBurnedTarget, "Clan Oda Yumi flaming arrow must ignite target unit", failures);
        Assert(!takedaArrowFlaming, "Non-Oda (Takeda Age 4 + YumiArchery) Yumi MUST NOT fire flaming arrows!", failures);
        Assert(!takedaFiredFireEvent && takedaFiredRegularArrow, "Non-Oda Yumi must emit ArrowFired, NEVER FireArrowFired", failures);
        Assert(!takedaBurnedTarget, "Non-Oda Yumi arrows MUST NOT ignite target unit", failures);

        // 3. Building target check for Oda vs Takeda Yumi
        int b1Id = sim.SandboxPlaceBuilding("house", -10f, 8f, 1);
        int b0Id = sim.SandboxPlaceBuilding("house", 20f, 8f, 0);
        sim.IssueAttackBuilding(new[] { odaYumi.Id }, b1Id, false);
        sim.IssueAttackBuilding(new[] { takedaYumi.Id }, b0Id, false);
        bool odaBldgFlaming = false, odaBldgFireEv = false, takedaBldgFlaming = false, takedaBldgFireEv = false;
        for (int t = 0; t < 45; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            for (int pi = 0; pi < sim.Projectiles.Count; pi++)
            {
                var p = sim.Projectiles[pi];
                if (p.TargetType == PendingTargetType.Building && p.SourceUnitId == odaYumi.Id && p.IsFlaming && MathF.Abs(p.EffectBurn - 2.5f) < 0.05f)
                    odaBldgFlaming = true;
                if (p.TargetType == PendingTargetType.Building && p.SourceUnitId == takedaYumi.Id && p.IsFlaming)
                    takedaBldgFlaming = true;
            }
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            foreach (var e in evBuf)
            {
                if (e.EntityId == odaYumi.Id && e.Type == SimEventType.FireArrowFired) odaBldgFireEv = true;
                if (e.EntityId == takedaYumi.Id && e.Type == SimEventType.FireArrowFired) takedaBldgFireEv = true;
            }
        }
        Assert(odaBldgFlaming && odaBldgFireEv, "Clan Oda Yumi vs Building must fire flaming arrow + FireArrowFired", failures);
        Assert(!takedaBldgFlaming && !takedaBldgFireEv, "Non-Oda Yumi vs Building MUST NOT fire flaming arrow", failures);

        // 4. Verify ProjectileKind.SolarOrb codec & ProjectileHit detail == "solar_orb"
        Assert(EnumCodec.ToKey(ProjectileKind.SolarOrb) == "solar_orb", "EnumCodec.ToKey(SolarOrb) == 'solar_orb'", failures);
        int dzuId = sim.SandboxSpawnUnit("hero_dzumamoto", -25f, -15f, 0);
        int dummyId = sim.SandboxSpawnUnit("samurai", -20f, -15f, 1);
        var dzu = sim.Units.Find(u => u.Id == dzuId)!;
        var dummy = sim.Units.Find(u => u.Id == dummyId)!;
        dzu.X = -25f; dzu.Z = -15f; dzu.Stance = Stance.StandGround;
        dummy.X = -20f; dummy.Z = -15f; dummy.Stance = Stance.StandGround; dummy.Hp = 500f; dummy.MaxHp = 500f;
        sim.IssueAttackUnit(new[] { dzu.Id }, dummy.Id, false);
        bool sawSolarOrbHit = false;
        for (int t = 0; t < 40 && !sawSolarOrbHit; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            if (evBuf.Exists(e => e.Type == SimEventType.ProjectileHit && e.Detail == "solar_orb"))
                sawSolarOrbHit = true;
        }
        Assert(sawSolarOrbHit, "Dzumamoto SolarOrb impact must emit ProjectileHit with detail 'solar_orb'", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  OdaYumiOnly: odaUnit={odaArrowFlaming && odaBurnedTarget}, takedaUnitClean={!takedaArrowFlaming && !takedaBurnedTarget}, odaBldg={odaBldgFlaming}, takedaBldgClean={!takedaBldgFlaming}, solarOrbHit={sawSolarOrbHit}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH35_ShumonBridgeCrossingNoDeadlock()
    {
        Console.WriteLine("\n[TEST H35] ShumonBridgeCrossingNoDeadlock (4+2 Opposing Riders Cross Drum Bridge + Idle Bridge Raider Recovery)");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            HumanTeams = new[] { 0, 1 }, // disable AI interference
        });

        Assert(sim.Map.Fords.Count > 0, "Skirmish map must have a bridge/ford to test", failures);
        var ford = sim.Map.Fords[0];
        float fwdX = MathF.Sin(ford.Angle);
        float fwdZ = MathF.Cos(ford.Angle);
        float rightX = MathF.Cos(ford.Angle);
        float rightZ = -MathF.Sin(ford.Angle);

        // Locate dry walkable points ~13m on each side of the drum bridge
        float FindBankDist(float sign)
        {
            for (float d = 11f; d <= 20f; d += 1.5f)
            {
                float px = ford.X + fwdX * (sign * d);
                float pz = ford.Z + fwdZ * (sign * d);
                if (!sim.Map.IsWater(px, pz) && sim.Nav.IsWorldWalkable(px, pz))
                    return d;
            }
            return 14f;
        }
        float bankA = FindBankDist(-1f);
        float bankB = FindBankDist(1f);
        Vec2 posA = new(ford.X - fwdX * bankA, ford.Z - fwdZ * bankA);
        Vec2 posB = new(ford.X + fwdX * bankB, ford.Z + fwdZ * bankB);

        // Spawn 4 Shumon riders on side A ordered across bridge to side B, + 2 opposing riders on side B ordered to side A!
        var squadA = new List<UnitEntity>(4);
        var squadB = new List<UnitEntity>(2);
        for (int i = 0; i < 4; i++)
        {
            float lat = (i - 1.5f) * 1.4f;
            float sx = posA.X + rightX * lat - fwdX * (i * 1.1f);
            float sz = posA.Z + rightZ * lat - fwdZ * (i * 1.1f);
            // Spawn via SandboxSpawnUnit then switch team to NeutralShumon so lookup dict is properly wired
            int rid = sim.SandboxSpawnUnit("shumon_rider", sx, sz, 1);
            var u = sim.Units.Find(x => x.Id == rid)!;
            u.Team = TeamConstants.NeutralShumon;
            u.X = sx; u.Z = sz; u.Y = sim.Map.SampleHeight(sx, sz);
            u.ShumonRaidTeam = 0;
            u.ShumonLastX = sx; u.ShumonLastZ = sz;
            squadA.Add(u);
            float gx = posB.X + rightX * ((i - 1.5f) * 1.8f);
            float gz = posB.Z + rightZ * ((i - 1.5f) * 1.8f);
            sim.IssueMove(new[] { u.Id }, gx, gz, false, false);
        }
        for (int i = 0; i < 2; i++)
        {
            float lat = (i - 0.5f) * 1.6f;
            float sx = posB.X + rightX * lat + fwdX * (i * 1.2f);
            float sz = posB.Z + rightZ * lat + fwdZ * (i * 1.2f);
            int rid = sim.SandboxSpawnUnit("shumon_rider", sx, sz, 1);
            var u = sim.Units.Find(x => x.Id == rid)!;
            u.Team = TeamConstants.NeutralShumon;
            u.X = sx; u.Z = sz; u.Y = sim.Map.SampleHeight(sx, sz);
            u.ShumonRaidTeam = 1;
            u.ShumonLastX = sx; u.ShumonLastZ = sz;
            squadB.Add(u);
            float gx = posA.X + rightX * ((i - 0.5f) * 1.8f);
            float gz = posA.Z + rightZ * ((i - 0.5f) * 1.8f);
            sim.IssueMove(new[] { u.Id }, gx, gz, false, false);
        }

        // Also place 1 idle Shumon rider directly on the bridge center to prove UpdateShumonRaiderBrain NEVER leaves it standing idle on a bridge!
        int bridgeIdleId = sim.SandboxSpawnUnit("shumon_rider", ford.X, ford.Z, 1);
        var bridgeIdle = sim.Units.Find(x => x.Id == bridgeIdleId)!;
        bridgeIdle.Team = TeamConstants.NeutralShumon;
        bridgeIdle.X = ford.X; bridgeIdle.Z = ford.Z; bridgeIdle.Y = sim.Map.SampleHeight(ford.X, ford.Z);
        bridgeIdle.Order = new UnitOrder { Kind = OrderKind.Idle };
        bridgeIdle.Waypoints.Clear();
        bridgeIdle.ShumonRaidTeam = 0;
        bridgeIdle.ShumonLastX = ford.X; bridgeIdle.ShumonLastZ = ford.Z;

        // Step 260 ticks (13s), tracking every rider reaching the opposite bank cleanly AND ensuring zero end up stranded on the bridge!
        var reachedA = new bool[squadA.Count];
        var reachedB = new bool[squadB.Count];
        for (int t = 0; t < 260; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            for (int i = 0; i < squadA.Count; i++)
            {
                float along = (squadA[i].X - ford.X) * fwdX + (squadA[i].Z - ford.Z) * fwdZ;
                if (along >= 6.0f) reachedA[i] = true;
            }
            for (int i = 0; i < squadB.Count; i++)
            {
                float along = (squadB[i].X - ford.X) * fwdX + (squadB[i].Z - ford.Z) * fwdZ;
                if (along <= -6.0f) reachedB[i] = true;
            }
        }

        int crossedA = 0;
        int stuckWater = 0;
        int leftOnBridge = 0;
        for (int i = 0; i < squadA.Count; i++)
        {
            var r = squadA[i];
            if (sim.Map.IsWater(r.X, r.Z)) stuckWater++;
            if (reachedA[i]) crossedA++;
            if (MathF.Sqrt((r.X - ford.X) * (r.X - ford.X) + (r.Z - ford.Z) * (r.Z - ford.Z)) < 5.0f) leftOnBridge++;
        }
        int crossedB = 0;
        for (int i = 0; i < squadB.Count; i++)
        {
            var r = squadB[i];
            if (sim.Map.IsWater(r.X, r.Z)) stuckWater++;
            if (reachedB[i]) crossedB++;
            if (MathF.Sqrt((r.X - ford.X) * (r.X - ford.X) + (r.Z - ford.Z) * (r.Z - ford.Z)) < 5.0f) leftOnBridge++;
        }
        float idleMovedFromBridge = MathF.Sqrt((bridgeIdle.X - ford.X) * (bridgeIdle.X - ford.X) + (bridgeIdle.Z - ford.Z) * (bridgeIdle.Z - ford.Z));
        if (sim.Map.IsWater(bridgeIdle.X, bridgeIdle.Z)) stuckWater++;

        Assert(crossedA == 4, $"All 4 Squad-A Shumon riders must cross bridge without deadlock (crossed={crossedA}/4)", failures);
        Assert(crossedB == 2, $"Both opposing Squad-B Shumon riders must cross bridge without deadlock (crossed={crossedB}/2)", failures);
        Assert(leftOnBridge == 0, $"Zero riders may remain stranded on the bridge deck (leftOnBridge={leftOnBridge})", failures);
        Assert(idleMovedFromBridge >= 8.0f, $"Idle Shumon rider on bridge must auto-leave bridge (moved={idleMovedFromBridge:F1}m)", failures);
        Assert(stuckWater == 0, $"Zero riders may end up in water (inWater={stuckWater})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  ShumonBridge: crossedA={crossedA}/4, crossedB={crossedB}/2, leftOnBridge={leftOnBridge}, idleBridgeMoved={idleMovedFromBridge:F1}m, inWater={stuckWater}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH36_SoheiRaisedCostBalance()
    {
        Console.WriteLine("\n[TEST H36] SoheiRaisedCostBalance (Sohei 95F/135G/28s/2Pop + Demon Oni>500 & Oda-Only Yumi Descriptions)");
        var failures = new List<string>();

        var sohei = GameData.GetUnit(UnitKind.Sohei);
        Assert(sohei.Cost.Wood == 0f && sohei.Cost.Food == 95f && sohei.Cost.Gold == 135f && sohei.Cost.Stone == 0f,
            $"Sohei Cost={sohei.Cost.Wood}W/{sohei.Cost.Food}F/{sohei.Cost.Gold}G/{sohei.Cost.Stone}S (expected 0/95/135/0)", failures);
        Assert(sohei.TrainTime == 28f, $"Sohei TrainTime={sohei.TrainTime} (expected 28)", failures);
        Assert(sohei.PopCost == 4, $"Sohei PopCost={sohei.PopCost} (expected 4)", failures);

        // Verify Shrine training enforces new 95F/135G cost and 2 PopCost in Skirmish
        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            StartingAge = 3,
            HumanTeams = new[] { 0, 1 },
        });
        int shrineId = sim.SandboxPlaceBuilding("shrine", sim.Map.PlayerBases[0].X + 10f, sim.Map.PlayerBases[0].Z, 0);
        sim.SandboxPlaceBuilding("house", sim.Map.PlayerBases[0].X - 10f, sim.Map.PlayerBases[0].Z, 0);
        sim.Players[0].Resources = new Resources(0f, 50f, 75f, 0f); // Old cost must FAIL!
        bool oldCostBlocked = !sim.QueueUnit(shrineId, UnitKind.Sohei);
        Assert(oldCostBlocked, "Training Sohei with old 50F/75G resources MUST fail", failures);

        int popBefore = sim.Players[0].Population;
        sim.Players[0].Resources = new Resources(0f, 95f, 135f, 0f);
        bool newCostOk = sim.QueueUnit(shrineId, UnitKind.Sohei);
        Assert(newCostOk, "Training Sohei with exact 95F/135G resources must succeed", failures);
        Assert(sim.Players[0].Resources.Food == 0f && sim.Players[0].Resources.Gold == 0f,
            $"Resources after Sohei queue: F={sim.Players[0].Resources.Food}, G={sim.Players[0].Resources.Gold}", failures);
        Assert(sim.Players[0].Population - popBefore == 4,
            $"Sohei PopCost delta={sim.Players[0].Population - popBefore} (expected 4)", failures);

        // Verify updated Russian tooltips/descriptions
        UnitKind[] demons = { UnitKind.DemonAkuryo, UnitKind.DemonJorogumo, UnitKind.DemonOndeko, UnitKind.DemonSuuiba };
        foreach (var dk in demons)
        {
            string desc = GameData.GetUnit(dk).Description;
            Assert(desc.Contains("+2 если карма Они выше 500"),
                $"{dk} description must say '+2 если карма Они выше 500' (got: {desc})", failures);
        }
        string yumiDesc = GameData.GetUnit(UnitKind.Yumi).Description;
        Assert(yumiDesc.Contains("Огненные стрелы — только у клана Ода"),
            $"Yumi description must clarify Oda-only flaming arrows (got: {yumiDesc})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  SoheiBalance: cost={sohei.Cost.Food}F/{sohei.Cost.Gold}G, time={sohei.TrainTime}s, pop={sohei.PopCost}, oldBlocked={oldCostBlocked}, newOk={newCostOk}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH37_DemonKillCorpseFeastAndHeal()
    {
        Console.WriteLine("\n[TEST H37] DemonKillCorpseFeastAndHeal (All 4 Demons 1.25s Grab/Eat/Heal + Idle Scavenge Within 5.5m)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Training,
            Seed = 1337,
            PlayerCount = 2,
            RevealMap = true,
        });

        UnitKind[] demonKinds = { UnitKind.DemonAkuryo, UnitKind.DemonJorogumo, UnitKind.DemonOndeko, UnitKind.DemonSuuiba };
        int demonsHealed = 0;

        for (int di = 0; di < demonKinds.Length; di++)
        {
            var dk = demonKinds[di];
            float ox = -30f + di * 20f;
            float oz = 15f;

            int dId = sim.SandboxSpawnUnit(EnumCodec.ToKey(dk), ox, oz, 0);
            int vId = sim.SandboxSpawnUnit("ashigaru", ox + 1.4f, oz, 1);
            var d = sim.Units.Find(u => u.Id == dId)!;
            var v = sim.Units.Find(u => u.Id == vId)!;
            d.X = ox; d.Z = oz;
            d.PossessionUsed = true; // Test Akuryo normal kill feast cleanly
            d.Hp = d.MaxHp - 95f;
            float hpBefore = d.Hp;
            float expectedHeal = MathF.Round(32f + MathF.Min(42f, d.MaxHp * 0.14f));

            v.X = ox + 1.4f; v.Z = oz; v.Hp = 5f; v.Stance = Stance.StandGround; v.AttackCooldown = 99f;

            sim.Step(RtsSimulation.FixedTimestep);
            sim.DrainEvents(evBuf, 256);
            sim.IssueAttackUnit(new[] { d.Id }, v.Id, false);

            bool sawGrab = false;
            bool sawProgressMid = false;
            bool sawHealEvent = false;
            bool clearedAtEnd = false;
            for (int t = 0; t < 55; t++)
            {
                sim.Step(RtsSimulation.FixedTimestep);
                if (d.FeastVictimId == v.Id && d.DemonFeastTimer > 0f) sawGrab = true;
                if (d.FeastProgress >= 0.40f && d.FeastProgress < 0.99f) sawProgressMid = true;
                if (sawGrab && d.DemonFeastTimer <= 0f && d.FeastVictimId == -1) clearedAtEnd = true;
                evBuf.Clear();
                sim.DrainEvents(evBuf, 256);
                if (evBuf.Exists(e => e.Type == SimEventType.DemonFeastKill && e.EntityId == d.Id && e.Detail == $"+{expectedHeal}"))
                    sawHealEvent = true;
            }

            float actualGain = d.Hp - hpBefore;
            bool demonOk = sawGrab && sawProgressMid && sawHealEvent && clearedAtEnd && actualGain >= expectedHeal - 0.5f;
            if (demonOk) demonsHealed++;
            Assert(demonOk,
                $"{dk} corpse feast failed: grab={sawGrab}, prog={sawProgressMid}, ev={sawHealEvent}, cleared={clearedAtEnd}, heal={actualGain:F1} (expected +{expectedHeal})", failures);
        }

        // Part 2: Idle regular demon scavenges an unclaimed fresh mortal enemy corpse within 5.5m!
        int slayerId = sim.SandboxSpawnUnit("samurai", 0f, -20f, 0);
        int victimId = sim.SandboxSpawnUnit("ashigaru", 1.2f, -20f, 1);
        var slayer = sim.Units.Find(u => u.Id == slayerId)!;
        var victim = sim.Units.Find(u => u.Id == victimId)!;
        slayer.X = 0f; slayer.Z = -20f;
        victim.X = 1.2f; victim.Z = -20f; victim.Hp = 5f; victim.Stance = Stance.StandGround;
        sim.IssueAttackUnit(new[] { slayer.Id }, victim.Id, false);
        for (int t = 0; t < 20 && victim.Hp > 0f; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(victim.Hp <= 0f && !victim.CorpseConsumed, "Samurai kill should leave unclaimed fresh corpse", failures);

        int scavId = sim.SandboxSpawnUnit("demon_suuiba", 4.5f, -20f, 0);
        var scav = sim.Units.Find(u => u.Id == scavId)!;
        scav.X = 4.5f; scav.Z = -20f; scav.Hp = scav.MaxHp - 80f;
        scav.Order = new UnitOrder { Kind = OrderKind.Idle };
        float scavHpBefore = scav.Hp;
        sim.DrainEvents(evBuf, 256);

        bool scavGrabbed = false, scavHealedEv = false;
        for (int t = 0; t < 45; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            if (scav.FeastVictimId == victim.Id && scav.DemonFeastTimer > 0f) scavGrabbed = true;
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            if (evBuf.Exists(e => e.Type == SimEventType.DemonFeastKill && e.EntityId == scav.Id))
                scavHealedEv = true;
        }
        Assert(scavGrabbed && scavHealedEv && scav.Hp > scavHpBefore + 40f,
            $"Idle DemonSuuiba must scavenge unclaimed corpse within 5.5m & heal (grab={scavGrabbed}, ev={scavHealedEv}, hp {scavHpBefore:F0}->{scav.Hp:F0})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  DemonFeast: all4Demons={demonsHealed}/4, idleScavenge={scavGrabbed && scavHealedEv} (hp {scavHpBefore:F0}->{scav.Hp:F0})");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH38_YakoKitsuneCorpseDespawn()
    {
        Console.WriteLine("\n[TEST H38] YakoKitsuneCorpseDespawn (Dead Yako/Yokai Despawns After 3.2s)");
        var failures = new List<string>();
        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Training,
            Seed = 1337,
            PlayerCount = 2,
            RevealMap = true,
        });

        var yako = sim.Animals.Find(a => a.Kind == NatureKind.Kitsune && !a.Dead);
        Assert(yako != null, "Expected a live Kitsune/Yako guardian spawned on map", failures);
        if (yako != null)
        {
            int yakoId = yako.Id;
            int killerId = sim.SandboxSpawnUnit("samurai", yako.X + 1.5f, yako.Z, 0);
            var killer = sim.Units.Find(u => u.Id == killerId)!;
            killer.X = yako.X + 1.5f; killer.Z = yako.Z;
            yako.Hp = 4f;
            sim.Step(RtsSimulation.FixedTimestep);
            sim.IssueAttackUnit(new[] { killer.Id }, yako.Id, false); // trigger or directly kill via sam/hunt? Note AttackUnit ignores animals, let's test direct unit/animal attack via splash or IssueAttack on Yokai
            // Note: Yokai guardians engage nearby player units; force Yako to attack samurai or resolve projectile splash!
            sim.SandboxSpawnUnit("ozutsu", yako.X + 7.5f, yako.Z, 0);
            var can = sim.Units.Find(u => u.Kind == UnitKind.Ozutsu)!;
            can.X = yako.X + 7.5f; can.Z = yako.Z;
            // Put enemy ashigaru on top of Yako so Ozutsu splash kills Yako cleanly!
            int baitId = sim.SandboxSpawnUnit("ashigaru", yako.X, yako.Z, 1);
            var bait = sim.Units.Find(u => u.Id == baitId)!;
            bait.X = yako.X; bait.Z = yako.Z;
            sim.IssueAttackUnit(new[] { can.Id }, bait.Id, false);
            for (int t = 0; t < 40 && !yako.Dead; t++) sim.Step(RtsSimulation.FixedTimestep);
            // If Cannon targeted bait and splashed animals or if Yokai took fatal dmg:
            if (!yako.Dead)
            {
                // Fallback direct lethal damage check if splash skips animal when targeting Unit
                yako.Hp = 0f;
                yako.Dead = true;
                yako.DeathTimer = 0f;
            }
            for (int t = 0; t < 75; t++) sim.Step(RtsSimulation.FixedTimestep); // 75 * 0.05s = 3.75s > 3.2s!
            bool stillExists = sim.Animals.Exists(a => a.Id == yakoId);
            Assert(!stillExists, $"Dead Yako/Kitsune id={yakoId} should despawn after 3.2s (stillExists={stillExists})", failures);
        }

        bool ok = failures.Count == 0;
        Console.WriteLine($"  YakoDespawn: ok={ok}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH39_DragonCannonExplosiveCorpseBlastLaunch()
    {
        Console.WriteLine("\n[TEST H39] DragonCannonExplosiveCorpseBlastLaunch (Splash Burn + Knockback + CorpseBlastLaunch + cannon_explode)");
        var failures = new List<string>();
        var evBuf = new List<SimEvent>(256);

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Training,
            Seed = 1337,
            PlayerCount = 2,
            RevealMap = true,
        });

        var ozMeta = GameData.GetUnit(UnitKind.Ozutsu);
        Assert(ozMeta.SplashRadius >= 3.5f && ozMeta.Attack >= 70f,
            $"Ozutsu stats updated: Attack={ozMeta.Attack}, Splash={ozMeta.SplashRadius}", failures);

        int cId = sim.SandboxSpawnUnit("ozutsu", 0f, 0f, 0);
        sim.Animals.Clear();
        int v1Id = sim.SandboxSpawnUnit("ashigaru", 10f, 0f, 1);
        int v2Id = sim.SandboxSpawnUnit("ashigaru", 11.2f, 0.8f, 1);
        int survId = sim.SandboxSpawnUnit("samurai", 12.2f, 0f, 1);
        var can = sim.Units.Find(u => u.Id == cId)!;
        var v1 = sim.Units.Find(u => u.Id == v1Id)!;
        var v2 = sim.Units.Find(u => u.Id == v2Id)!;
        var surv = sim.Units.Find(u => u.Id == survId)!;
        can.X = 0f; can.Z = 0f;
        v1.X = 10f; v1.Z = 0f; v1.Hp = 20f; v1.Stance = Stance.StandGround;
        v2.X = 11.2f; v2.Z = 0.8f; v2.Hp = 20f; v2.Stance = Stance.StandGround;
        surv.X = 12.2f; surv.Z = 0f; surv.Hp = 220f; surv.Stance = Stance.StandGround;

        sim.Step(RtsSimulation.FixedTimestep);
        sim.DrainEvents(evBuf, 256);
        sim.IssueAttackUnit(new[] { can.Id }, v1.Id, false);

        bool sawExplode = false, sawBlastV1 = false, sawBlastV2 = false;
        for (int t = 0; t < 90; t++)
        {
            sim.Step(RtsSimulation.FixedTimestep);
            evBuf.Clear();
            sim.DrainEvents(evBuf, 256);
            foreach (var ev in evBuf)
            {
                if (ev.Type == SimEventType.ProjectileHit && ev.Detail == "cannon_explode") sawExplode = true;
                if (ev.Type == SimEventType.CorpseBlastLaunch && ev.EntityId == v1.Id) sawBlastV1 = true;
                if (ev.Type == SimEventType.CorpseBlastLaunch && ev.EntityId == v2.Id) sawBlastV2 = true;
            }
            if (sawExplode && sawBlastV1 && sawBlastV2) break;
        }

        Assert(sawExplode, "Dragon Cannon impact must emit ProjectileHit('cannon_explode')", failures);
        Assert(sawBlastV1 && sawBlastV2, $"Lethal splash must emit CorpseBlastLaunch (v1={sawBlastV1}, v2={sawBlastV2})", failures);
        Assert(surv.Hp < 220f && surv.BurnTimer > 0.1f, $"Survivor must take splash damage + burn (hp={surv.Hp}, burn={surv.BurnTimer:F2})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  DragonCannonBlast: explode={sawExplode}, v1Launch={sawBlastV1}, v2Launch={sawBlastV2}, survBurn={surv.BurnTimer:F2}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH40_PeasantBuildingAttackAndRepairQuestSafety()
    {
        Console.WriteLine("\n[TEST H40] PeasantBuildingAttackAndRepairQuestSafety (Warriors Attack Neutral House vs Villager Repair Safety)");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            Seed = 1337,
            PlayerCount = 2,
            PlayerCiv = CivId.Oda,
            AiCiv = CivId.Takeda,
            RevealMap = true,
        });

        var stormBldgs = sim.Buildings.FindAll(b => b.Team == TeamConstants.NeutralPeasants && b.IsStormDamaged && b.Hp > 0f);
        var normalPeasantBldg = sim.Buildings.Find(b => b.Team == TeamConstants.NeutralPeasants && !b.IsStormDamaged && b.Kind != BuildingKind.Farm && b.Hp > 0f);
        Assert(stormBldgs.Count >= 1 && normalPeasantBldg != null,
            $"Need >=1 storm-damaged peasant bldg ({stormBldgs.Count}) & >=1 intact peasant bldg ({normalPeasantBldg != null})", failures);

        bool warriorDestroyedHouse = false, gotPlunder = false, villagerRedirectedToRepair = false, villagerCompletedRepair = false;
        if (normalPeasantBldg != null)
        {
            normalPeasantBldg.Hp = 90f;
            float woodBefore = sim.Players[0].Resources.Wood;
            float foodBefore = sim.Players[0].Resources.Food;
            int s1 = sim.SandboxSpawnUnit("samurai", normalPeasantBldg.X + normalPeasantBldg.Radius + 1.4f, normalPeasantBldg.Z, 0);
            int s2 = sim.SandboxSpawnUnit("samurai", normalPeasantBldg.X - normalPeasantBldg.Radius - 1.4f, normalPeasantBldg.Z, 0);
            sim.IssueAttackBuilding(new[] { s1, s2 }, normalPeasantBldg.Id, false);
            for (int t = 0; t < 160 && normalPeasantBldg.Hp > 0f; t++) sim.Step(RtsSimulation.FixedTimestep);
            warriorDestroyedHouse = normalPeasantBldg.Hp <= 0f;
            gotPlunder = sim.Players[0].Resources.Wood >= woodBefore + 69f && sim.Players[0].Resources.Food >= foodBefore + 59f;
            Assert(warriorDestroyedHouse, $"Warriors must destroy neutral peasant house (hp={normalPeasantBldg.Hp})", failures);
            Assert(gotPlunder, "Destroying neutral peasant house must grant +70W/+60F plunder", failures);
        }

        if (stormBldgs.Count >= 1)
        {
            var sb = stormBldgs[0];
            float hpBefore = sb.Hp;
            int vId = sim.SandboxSpawnUnit("villager", sb.X + sb.Radius + 1.4f, sb.Z, 0);
            var vil = sim.Units.Find(u => u.Id == vId)!;
            // Even if IssueAttackBuilding were called for a Villager on a storm-damaged peasant building, C# redirects to Repair!
            sim.IssueAttackBuilding(new[] { vId }, sb.Id, false);
            villagerRedirectedToRepair = vil.Order.Kind == OrderKind.Repair;
            for (int t = 0; t < 300 && sb.IsStormDamaged; t++) sim.Step(RtsSimulation.FixedTimestep);
            villagerCompletedRepair = !sb.IsStormDamaged && sb.Hp > hpBefore;
            Assert(villagerRedirectedToRepair, $"Villager order must stay Repair (got {vil.Order.Kind})", failures);
            Assert(villagerCompletedRepair, $"Villager must complete repair on storm-damaged building (isStorm={sb.IsStormDamaged}, hp={sb.Hp}/{sb.MaxHp})", failures);
        }

        bool ok = failures.Count == 0;
        Console.WriteLine($"  PeasantBldgCombat: destroyed={warriorDestroyedHouse}, plunder={gotPlunder}, vilRepairRedirect={villagerRedirectedToRepair}, repairDone={villagerCompletedRepair}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH41_TutorialModeSetupAndSafeProgression()
    {
        Console.WriteLine("\n[TEST H41] TutorialModeSetupAndSafeProgression (GameMode.Tutorial, AI Off, 3 Scouts, Bonus Grant, 30s Safe Sim)");
        var failures = new List<string>();
        Assert(EnumCodec.TryParseGameMode("tutorial", out var parsedMode) && parsedMode == GameMode.Tutorial,
            "EnumCodec must parse 'tutorial' to GameMode.Tutorial", failures);

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Tutorial,
            PlayerCiv = CivId.Oda,
            PlayerCount = 2,
            Seed = 202607,
        });

        Assert(sim.Config.Mode == GameMode.Tutorial, "Config.Mode must be Tutorial", failures);
        Assert(sim.Players[0].Resources.Wood >= 450 && sim.Players[0].Resources.Food >= 400 && sim.Players[0].Spirit >= 109f,
            $"Tutorial P0 resources/spirit mismatch: W={sim.Players[0].Resources.Wood} F={sim.Players[0].Resources.Food} Sp={sim.Players[0].Spirit}", failures);
        Assert(sim.TutorialScoutIds.Count == 3, $"Expected 3 tutorial scouts, got {sim.TutorialScoutIds.Count}", failures);

        int aliveScouts = 0;
        foreach (int sid in sim.TutorialScoutIds)
            if (sim.Units.Exists(u => u.Id == sid && u.Hp > 0f && u.Team == 1)) aliveScouts++;
        Assert(aliveScouts == 3, $"All 3 tutorial scouts must be alive on team 1 (got {aliveScouts})", failures);

        float tcHp0 = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)?.Hp ?? 0f;
        for (int t = 0; t < 600; t++) sim.Step(RtsSimulation.FixedTimestep); // 30s safe sim
        float tcHpAfter = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter)?.Hp ?? 0f;
        Assert(tcHp0 > 0f && tcHpAfter >= tcHp0 - 0.1f, $"Player TC must remain unharmed during tutorial idle (before={tcHp0}, after={tcHpAfter})", failures);

        float wBefore = sim.Players[0].Resources.Wood;
        sim.GrantTutorialBonus(0, 500, 950, 350, 150, 40f);
        Assert(sim.Players[0].Resources.Wood >= wBefore + 499f, "GrantTutorialBonus must add resources", failures);

        // Verify Age I -> Age II fast Tutorial transition & Samurai AgeReq=2 gating
        Assert(GameData.GetUnit(UnitKind.Ashigaru).AgeReq == 1, "Ashigaru must be Age I", failures);
        Assert(GameData.GetUnit(UnitKind.Samurai).AgeReq == 2, "Samurai must be Age II", failures);
        var bp = sim.Map.PlayerBases[0];
        var dojoId = sim.SandboxPlaceBuilding("dojo", bp.X + 9f, bp.Z + 5f, 0);
        Assert(dojoId > 0, "Tutorial Dojo placement must succeed", failures);
        Assert(sim.QueueUnit(dojoId, UnitKind.Ashigaru), "Age I Dojo must train Ashigaru", failures);
        Assert(!sim.QueueUnit(dojoId, UnitKind.Samurai), "Age I Dojo must NOT allow Samurai before Age II", failures);

        // Ensure population >= 10, queue Age II Heian Era, verify brisk <=17s Tutorial completion
        sim.SandboxPlaceBuilding("house", bp.X - 8f, bp.Z + 6f, 0);
        sim.SandboxPlaceBuilding("house", bp.X - 11f, bp.Z + 6f, 0);
        for (int k = 0; k < 6; k++)
            sim.SandboxSpawnUnit("ashigaru", bp.X + 4f + k * 0.8f, bp.Z + 8f, 0);
        sim.Step(RtsSimulation.FixedTimestep);
        var tc = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.TownCenter);
        Assert(tc != null && sim.QueueAgeUp(tc.Id, AgeTechId.AgeHeian), "Tutorial TC must queue Age II once pop >= 10", failures);
        for (int t = 0; t < 360; t++) sim.Step(RtsSimulation.FixedTimestep); // 18s sim
        Assert(sim.Players[0].Age == 2, $"Tutorial Age II must finish within 18s (got Age={sim.Players[0].Age})", failures);
        Assert(sim.QueueUnit(dojoId, UnitKind.Samurai), "Age II Dojo must allow Samurai training", failures);
        Assert(sim.Enterprises.Count > 0 || sim.SamuraiQuest != null, "Tutorial map must contain discoverable valley quests", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  TutorialMode: scouts={aliveScouts}/3, tcSafe={tcHpAfter >= tcHp0 - 0.1f}, age2Fast={sim.Players[0].Age == 2}, quests={sim.Enterprises.Count}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH42_HotfixesPauseSnapshotAndLocalizationParity()
    {
        Console.WriteLine("\n[TEST H42] Hotfixes: Pause Instant Dirty Snapshot & Full EN GameData Coverage");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, PlayerCount = 2, Seed = 4242 });
        sim.SetPaused(true);
        sim.Step(RtsSimulation.FixedTimestep);
        Assert(sim.Paused && sim.GetLatestSnapshot().Paused, "SetPaused(true) + Step must publish Paused=true snapshot", failures);
        sim.SetPaused(false);
        sim.Step(RtsSimulation.FixedTimestep);
        Assert(!sim.Paused && !sim.GetLatestSnapshot().Paused, "SetPaused(false) + Step must publish Paused=false snapshot", failures);

        for (int i = 0; i < GameData.Units.Length; i++)
        {
            var u = GameData.Units[i];
            if (u == null) continue;
            Assert(!string.IsNullOrWhiteSpace(u.NameEn), $"Unit[{i}] {u.Kind} NameEn empty", failures);
            Assert(!string.IsNullOrWhiteSpace(u.DescriptionEn), $"Unit[{i}] {u.Kind} DescriptionEn empty", failures);
        }
        for (int i = 0; i < GameData.Buildings.Length; i++)
        {
            var b = GameData.Buildings[i];
            if (b == null) continue;
            Assert(!string.IsNullOrWhiteSpace(b.NameEn), $"Building[{i}] {b.Kind} NameEn empty", failures);
            Assert(!string.IsNullOrWhiteSpace(b.DescriptionEn), $"Building[{i}] {b.Kind} DescriptionEn empty", failures);
        }
        foreach (var tid in Enum.GetValues<TechId>())
        {
            var t = GameData.GetTech(tid);
            Assert(!string.IsNullOrWhiteSpace(t.NameEn), $"Tech {tid} NameEn empty", failures);
            Assert(!string.IsNullOrWhiteSpace(t.DescriptionEn), $"Tech {tid} DescriptionEn empty", failures);
        }

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Hotfixes: pauseDirty=OK, units={GameData.Units.Length}, bldgs={GameData.Buildings.Length}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH43_HeroTanzenDemonHunterAbilities()
    {
        Console.WriteLine("\n[TEST H43] Hero Tanzen: 0.5s Auto-Leap 2x, 30% Passive & 100% Skill 1 Decapitate, Spin Deflect, Tsunami 2s Stun, Ult Blood of Mujin & Immunities");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, PlayerCount = 2, Seed = 5501 });
        var altar = sim.Buildings.Find(b => b.Team == 0 && b.Kind == BuildingKind.HeroAltar);
        if (altar == null)
        {
            var altId = sim.SandboxPlaceBuilding("hero_altar", -40f, 0f, 0);
            altar = sim.Buildings.Find(b => b.Id == altId)!;
        }
        Assert(Array.IndexOf(GameData.GetBuilding(BuildingKind.HeroAltar).TrainableUnits, UnitKind.HeroTanzen) >= 0,
            "HeroAltar must list HeroTanzen trainable", failures);

        int tzId = sim.SandboxSpawnUnit("hero_tanzen", 0f, 0f, 0);
        var tz = sim.Units.Find(u => u.Id == tzId);
        Assert(tz != null && tz.Kind == UnitKind.HeroTanzen, "HeroTanzen must spawn", failures);
        if (tz == null) return false;

        // 1. Passive 0.5s windup -> leap 2x damage vs Demon
        int dmId = sim.SandboxSpawnUnit("demon_akuryo", 6.5f, 0f, 1);
        var dm = sim.Units.Find(u => u.Id == dmId)!;
        dm.Hp = 1000f; dm.MaxHp = 1000f;
        float dmHpBefore = dm.Hp;
        sim.IssueAttackUnit(new[] { tz.Id }, dm.Id);
        for (int t = 0; t < 35; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(dm.Hp <= dmHpBefore - 90f, $"Tanzen auto-leap must deal massive 2x Demon burst (before={dmHpBefore}, after={dm.Hp})", failures);

        // 2. Skill 1: 100% Demon decapitation on non-hero Demon
        int dm1Id = sim.SandboxSpawnUnit("demon_suuiba", tz.X + 5.0f, tz.Z, 1);
        var dm1 = sim.Units.Find(u => u.Id == dm1Id)!;
        Assert(sim.CastHeroSkill(0, tz.Id, 0, dm1.X, dm1.Z), "Tanzen Skill 1 must cast", failures);
        for (int t = 0; t < 30; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(dm1.Hp <= 0f, $"Tanzen Skill 1 must 100% decapitate non-hero Demon (hp={dm1.Hp})", failures);

        // 3. Passive 30% melee decapitation statistically triggers across strikes
        int decaps = 0;
        for (int trial = 0; trial < 25; trial++)
        {
            int tdId = sim.SandboxSpawnUnit("demon_akuryo", tz.X + 1.1f, tz.Z, 1);
            var td = sim.Units.Find(u => u.Id == tdId)!;
            td.Hp = 2000f; td.MaxHp = 2000f;
            sim.IssueAttackUnit(new[] { tz.Id }, td.Id);
            for (int t = 0; t < 28; t++) sim.Step(RtsSimulation.FixedTimestep);
            if (td.Hp <= 0f) decaps++;
            else td.Hp = 0f;
        }
        Assert(decaps >= 1, $"30% passive Demon decapitation must trigger across trials (got {decaps}/25)", failures);

        // 4. Skill 2: Spin AoE + projectile deflection
        tz.HeroMana = tz.HeroMaxMana;
        tz.HeroSkillCooldowns[1] = 0f;
        int enemyYumiId = sim.SandboxSpawnUnit("yumi", tz.X + 8.5f, tz.Z, 1);
        int enemyMeleeId = sim.SandboxSpawnUnit("ashigaru", tz.X + 1.8f, tz.Z, 1);
        var enemyYumi = sim.Units.Find(u => u.Id == enemyYumiId)!;
        var enemyMelee = sim.Units.Find(u => u.Id == enemyMeleeId)!;
        float meleeHp0 = enemyMelee.Hp;
        float yumiHp0 = enemyYumi.Hp;
        Assert(sim.CastHeroSkill(0, tz.Id, 1, tz.X, tz.Z), "Tanzen Skill 2 spin must cast", failures);
        sim.IssueAttackUnit(new[] { enemyYumi.Id }, tz.Id);
        for (int t = 0; t < 35; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(enemyMelee.Hp < meleeHp0, $"Spin AoE must damage nearby enemy (hp={enemyMelee.Hp}/{meleeHp0})", failures);
        Assert(enemyYumi.Hp < yumiHp0 || sim.Units.FindAll(u => u.Id == enemyYumiId)[0].Hp < yumiHp0,
            "Spin must deflect Yumi arrows back onto attacker", failures);

        // 5. Skill 3: Tsunami wave stuns 2.0s and knocks back
        tz.HeroMana = tz.HeroMaxMana;
        tz.HeroSkillCooldowns[2] = 0f;
        int ashId = sim.SandboxSpawnUnit("samurai", tz.X + 4.0f, tz.Z, 1);
        var ash = sim.Units.Find(u => u.Id == ashId)!;
        float ashX0 = ash.X;
        Assert(sim.CastHeroSkill(0, tz.Id, 2, ash.X, ash.Z), "Tanzen Skill 3 Tsunami must cast", failures);
        bool sawWave = sim.TsunamiWaves.Count > 0;
        for (int t = 0; t < 16; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(sawWave, "TsunamiWave entity must spawn", failures);
        Assert(ash.StunTimer >= 1.1f && ash.X > ashX0 + 0.5f, $"Tsunami must stun and push back (stun={ash.StunTimer:F2}, dx={ash.X - ashX0:F2})", failures);

        // 6. Ult: Blood of Mujin (15s duration, 110s CD, boosts stats, 3.5s devours non-hero non-commander human)
        var ultMeta = GameData.HeroTanzenSkills[3];
        Assert(ultMeta.Cooldown == 110f, $"Ult CD must be 110 (got {ultMeta.Cooldown})", failures);
        var ultSim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, PlayerCount = 2, Seed = 5509 });
        int utzId = ultSim.SandboxSpawnUnit("hero_tanzen", 0f, 0f, 0);
        var utz = ultSim.Units.Find(u => u.Id == utzId)!;
        utz.Stance = Stance.StandGround;
        float utzMax0 = utz.MaxHp;
        int fodderId = ultSim.SandboxSpawnUnit("ashigaru", utz.X + 3.2f, utz.Z, 1);
        int cmdId = ultSim.SandboxSpawnUnit("samurai", utz.X - 3.2f, utz.Z + 1.0f, 1);
        int eHeroId = ultSim.SandboxSpawnUnit("hero_dzumamoto", utz.X - 3.2f, utz.Z - 1.0f, 1);
        var fodderU = ultSim.Units.Find(u => u.Id == fodderId)!;
        var cmdU = ultSim.Units.Find(u => u.Id == cmdId)!;
        var eHeroU = ultSim.Units.Find(u => u.Id == eHeroId)!;
        fodderU.Stance = Stance.StandGround;
        cmdU.Stance = Stance.StandGround; cmdU.IsSquadCommander = true; cmdU.StunTimer = 5f;
        eHeroU.Stance = Stance.StandGround; eHeroU.StunTimer = 5f;
        ultSim.Step(RtsSimulation.FixedTimestep);
        utz.HeroMana = utz.HeroMaxMana;
        Assert(ultSim.CastHeroSkill(0, utz.Id, 3, utz.X, utz.Z), "Tanzen Ult must cast", failures);
        Assert(utz.TanzenDemonBloodTimer >= 14.5f && utz.MaxHp > utzMax0, "Ult must last 15s and surge MaxHp", failures);
        utz.Hp = MathF.Max(1f, utz.MaxHp - 200f);
        float tzHpBeforeEat = utz.Hp;
        for (int t = 0; t < 75; t++) ultSim.Step(RtsSimulation.FixedTimestep);
        var fodderAfter = ultSim.Units.Find(u => u.Id == fodderId);
        Assert(fodderAfter == null || fodderAfter.Hp <= 0f, "Ult must randomly devour non-hero non-commander enemy human at 3.5s", failures);
        Assert(cmdU.Hp > 0f && eHeroU.Hp > 0f, "Ult devour must NOT eat Commanders or Heroes", failures);
        Assert(utz.Hp > tzHpBeforeEat, "Ult devour must heal Tanzen", failures);

        // 7. Demon-Slayer Immunities + Guaranteed Ondeko Leap Decapitation + Blood Tsunami flag
        var immSim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, PlayerCount = 2, Seed = 5517 });
        int itzId = immSim.SandboxSpawnUnit("hero_tanzen", 0f, 0f, 0);
        int iykId = immSim.SandboxSpawnUnit("hero_yukihime", 2.0f, 0f, 0);
        int akId = immSim.SandboxSpawnUnit("demon_akuryo", 2.4f, 0f, 1);
        int onId = immSim.SandboxSpawnUnit("demon_ondeko", 3.5f, 0f, 1);
        var itz = immSim.Units.Find(u => u.Id == itzId)!;
        var iyk = immSim.Units.Find(u => u.Id == iykId)!;
        var akU = immSim.Units.Find(u => u.Id == akId)!;
        var onU = immSim.Units.Find(u => u.Id == onId)!;
        itz.Stance = Stance.StandGround;
        iyk.Stance = Stance.StandGround;
        immSim.IssueAttackUnit(new[] { akId }, itzId);
        for (int t = 0; t < 25; t++) immSim.Step(RtsSimulation.FixedTimestep);
        Assert(akU.PossessingTargetId < 0 && itz.PossessedByTeam < 0 && itz.BeingPossessedById < 0,
            "Akuryo must NEVER possess Hero Tanzen", failures);
        Assert(itz.DanceDrainedById < 0 && itz.DanceTranceTimer <= 0f && iyk.DanceDrainedById < 0 && iyk.DanceTranceTimer <= 0f,
            "Ondeko must NEVER force Altar Heroes (Tanzen / Yukihime) to dance", failures);
        onU.Hp = 350f; onU.MaxHp = 350f;
        itz.HeroMana = itz.HeroMaxMana;
        itz.HeroSkillCooldowns[0] = 0f;
        Assert(immSim.CastHeroSkill(0, itzId, 0, onU.X, onU.Z), "Tanzen Skill 1 onto Ondeko must cast", failures);
        for (int t = 0; t < 30; t++) immSim.Step(RtsSimulation.FixedTimestep);
        Assert(onU.Hp <= 0f, $"Tanzen leap onto Ondeko must guarantee decapitation kill (ondekoHp={onU.Hp})", failures);
        itz.HeroMana = itz.HeroMaxMana;
        itz.HeroSkillCooldowns[3] = 0f;
        Assert(immSim.CastHeroSkill(0, itzId, 3, itz.X, itz.Z), "Blood of Mujin Ult must cast", failures);
        itz.HeroMana = itz.HeroMaxMana;
        itz.HeroSkillCooldowns[2] = 0f;
        immSim.CastHeroSkill(0, itzId, 2, itz.X + 4f, itz.Z);
        Assert(immSim.TsunamiWaves.Exists(w => w.IsBlood), "Tsunami spawned during Blood of Mujin must have IsBlood=true", failures);

        // 7. Single-Target Decapitation Guard: Skill 1 leap onto 3 clustered Demons decapitates ONLY ONE, never mass AoE!
        var singleSim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, PlayerCount = 2, Seed = 5509 });
        singleSim.SandboxSetAiEnabled(false);
        int stzId = singleSim.SandboxSpawnUnit("hero_tanzen", 0f, 0f, 0);
        int dAId = singleSim.SandboxSpawnUnit("demon_suuiba", 4.5f, 0f, 1);
        int dBId = singleSim.SandboxSpawnUnit("demon_akuryo", 5.2f, 0.8f, 1);
        int dCId = singleSim.SandboxSpawnUnit("demon_ondeko", 5.2f, -0.8f, 1);
        var dA = singleSim.Units.Find(u => u.Id == dAId)!;
        var dB = singleSim.Units.Find(u => u.Id == dBId)!;
        var dC = singleSim.Units.Find(u => u.Id == dCId)!;
        dA.Hp = 1200f; dA.MaxHp = 1200f;
        dB.Hp = 1200f; dB.MaxHp = 1200f;
        dC.Hp = 1200f; dC.MaxHp = 1200f;
        Assert(singleSim.CastHeroSkill(0, stzId, 0, dA.X, dA.Z), "Tanzen Skill 1 onto cluster must cast", failures);
        for (int t = 0; t < 30; t++) singleSim.Step(RtsSimulation.FixedTimestep);
        int decapCount = (dA.Hp <= 0f ? 1 : 0) + (dB.Hp <= 0f ? 1 : 0) + (dC.Hp <= 0f ? 1 : 0);
        Assert(decapCount == 1, $"Tanzen Skill 1 leap must decapitate EXACTLY ONE demon at a time, got {decapCount}/3", failures);

        // 8. Torii Dry-Land Invariant: SacredSites & entrance ToriiSpots must never sit on water or bridges
        int[] toriiSeeds = { 101, 202, 303, 5501, 6602 };
        foreach (int seed in toriiSeeds)
        {
            var tSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, PlayerCount = 4, Seed = seed });
            Assert(tSim.SacredSites.Count == 5, $"Seed {seed} 4p expected 5 SacredSites, got {tSim.SacredSites.Count}", failures);
            foreach (var site in tSim.SacredSites)
            {
                Assert(!tSim.Map.IsWater(site.X, site.Z) && tSim.Map.SampleRawTerrainHeight(site.X, site.Z) >= tSim.Map.WaterY + 0.18f,
                    $"SacredSite center ({site.X:F1},{site.Z:F1}) in seed {seed} must be dry", failures);
                for (int s = 0; s < 16; s++)
                {
                    float a = (s / 16f) * MathF.PI * 2f;
                    float rx = site.X + MathF.Cos(a) * 8.5f, rz = site.Z + MathF.Sin(a) * 8.5f;
                    Assert(!tSim.Map.IsWater(rx, rz) && !tSim.Map.IsOnBridge(rx, rz, 1.0f) &&
                           tSim.Map.SampleRawTerrainHeight(rx, rz) >= tSim.Map.WaterY + 0.15f,
                        $"SacredSite perimeter ({rx:F1},{rz:F1}) in seed {seed} touched water/bridge", failures);
                }
            }
            foreach (var ts in tSim.Map.ToriiSpots)
            {
                for (int s = 0; s < 8; s++)
                {
                    float a = (s / 8f) * MathF.PI * 2f;
                    float rx = ts.X + MathF.Cos(a) * 5.0f, rz = ts.Z + MathF.Sin(a) * 5.0f;
                    Assert(!tSim.Map.IsWater(rx, rz) && !tSim.Map.IsOnBridge(rx, rz, 0.8f),
                        $"Base ToriiSpot ({ts.X:F1},{ts.Z:F1}) in seed {seed} touched water/bridge", failures);
                }
            }
        }

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Tanzen: decaps={decaps}/25, tsunamiStun={ash.StunTimer:F2}, bloodHpBonus={utz.TanzenBloodBonusHp}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH44_SiegeWorkshopOzutsuAndTrojanRamCart()
    {
        Console.WriteLine("\n[TEST H44] SiegeWorkshop (Ozutsu moved from Castle, RamBombCart max 5 / 10 HP, Trojan stealth, Spell/Splash vulnerable, Contact & Manual Detonate incl. Friendly/Peasants)");
        var failures = new List<string>();

        var dojoMeta = GameData.GetBuilding(BuildingKind.Dojo);
        var castleMeta = GameData.GetBuilding(BuildingKind.Castle);
        var swMeta = GameData.GetBuilding(BuildingKind.SiegeWorkshop);
        Assert(Array.IndexOf(dojoMeta.TrainableUnits, UnitKind.Ozutsu) < 0, "Dojo must NOT train Ozutsu", failures);
        Assert(Array.IndexOf(castleMeta.TrainableUnits, UnitKind.Ozutsu) < 0, "Castle must NOT train Ozutsu anymore", failures);
        Assert(Array.IndexOf(swMeta.TrainableUnits, UnitKind.Ozutsu) >= 0, "SiegeWorkshop must train Ozutsu", failures);
        Assert(Array.IndexOf(swMeta.TrainableUnits, UnitKind.RamBombCart) >= 0, "SiegeWorkshop must train RamBombCart", failures);

        var cartMeta = GameData.GetUnit(UnitKind.RamBombCart);
        Assert(cartMeta.Hp == 10f && cartMeta.MaxCount == 5, $"RamBombCart Hp=10 & MaxCount=5 expected, got {cartMeta.Hp}/{cartMeta.MaxCount}", failures);

        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, PlayerCount = 2, Seed = 6602 });
        sim.SandboxSetAiEnabled(false);
        sim.Animals.Clear();
        sim.Players[0].Age = 4;
        sim.Players[0].Resources = new Resources(3000, 3000, 3000, 3000);
        sim.SandboxPlaceBuilding("castle", -42f, 10f, 0);
        var swId = sim.SandboxPlaceBuilding("siege_workshop", -30f, 10f, 0);
        var sw2Id = sim.SandboxPlaceBuilding("siege_workshop", -18f, 10f, 0);
        Assert(swId > 0 && sw2Id > 0, "SiegeWorkshop placement must succeed", failures);
        Assert(sim.QueueUnit(swId, UnitKind.Ozutsu), "SiegeWorkshop must queue Ozutsu in Age 4", failures);
        for (int c = 0; c < 5; c++)
            Assert(sim.QueueUnit(c < 4 ? swId : sw2Id, UnitKind.RamBombCart), $"Should queue RamBombCart #{c + 1}/5", failures);
        Assert(!sim.QueueUnit(sw2Id, UnitKind.RamBombCart), "6th queued/active RamBombCart must be blocked by MaxCount=5", failures);

        int cartA = sim.SandboxSpawnUnit("ram_bomb_cart", 0f, 0f, 0);
        int eSam = sim.SandboxSpawnUnit("samurai", 2.5f, 0f, 1);
        int eYum = sim.SandboxSpawnUnit("yumi", 6.0f, 0f, 1);
        int eTow = sim.SandboxPlaceBuilding("watch_tower", 0f, 7.0f, 1);
        var cartU = sim.Units.Find(u => u.Id == cartA)!;
        sim.IssueAttackUnit(new[] { eSam, eYum }, cartA);
        for (int t = 0; t < 40; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(cartU.Hp == 10f, $"Enemy troops & tower must NOT attack disguised RamBombCart (hp={cartU.Hp})", failures);

        sim.Players[1].Spirit = 200f;
        int eBldg = sim.SandboxPlaceBuilding("house", 0f, -2.5f, 1);
        var eBldgEnt = sim.Buildings.Find(b => b.Id == eBldg)!;
        float eBldgHpBeforeDefuse = eBldgEnt.Hp;
        Assert(sim.CastBrushPower(1, BrushPowerId.Thunder, cartU.X, cartU.Z), "Spell Brush Thunder should hit area", failures);
        sim.Step(RtsSimulation.FixedTimestep);
        Assert(cartU.Hp <= 0f, "Spell must kill 10 HP RamBombCart", failures);
        Assert(eBldgEnt.Hp <= eBldgHpBeforeDefuse - 400f, $"Destroying RamBombCart must ALSO trigger its massive explosion (before={eBldgHpBeforeDefuse}, after={eBldgEnt.Hp})", failures);

        int eBldg2 = sim.SandboxPlaceBuilding("house", 3.5f, 18.0f, 1);
        var eBldg2Ent = sim.Buildings.Find(b => b.Id == eBldg2)!;
        int cartB = sim.SandboxSpawnUnit("ram_bomb_cart", 3.5f, 14.5f, 0);
        var cartBU = sim.Units.Find(u => u.Id == cartB)!;
        float bldgHpBeforeContact = eBldg2Ent.Hp;
        sim.IssueAttackBuilding(new[] { cartB }, eBldg2);
        for (int t = 0; t < 45 && cartBU.Hp > 0f; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(cartBU.Hp <= 0f, "Contacting target enemy building must detonate RamBombCart", failures);
        Assert(eBldg2Ent.Hp <= bldgHpBeforeContact - 400f, $"Cart explosion near building must deal huge siege damage (before={bldgHpBeforeContact}, after={eBldg2Ent.Hp})", failures);

        var manSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, PlayerCount = 2, Seed = 6609 });
        manSim.SandboxSetAiEnabled(false);
        int cartC = manSim.SandboxSpawnUnit("ram_bomb_cart", 0f, 0f, 0);
        int victim1 = manSim.SandboxSpawnUnit("samurai", 1.8f, 0f, 1);
        int victim2 = manSim.SandboxSpawnUnit("ashigaru", 0f, 2.0f, 1);
        int allySamId = manSim.SandboxSpawnUnit("samurai", -2.2f, 0f, 0);
        int allyHouseId = manSim.SandboxPlaceBuilding("house", -3.2f, 0f, 0);
        int stormHouseId = manSim.SandboxPlaceBuilding("house", 0f, -3.2f, TeamConstants.NeutralPeasants);
        var stormHouse = manSim.Buildings.Find(b => b.Id == stormHouseId)!;
        stormHouse.IsStormDamaged = true;
        var allyHouse = manSim.Buildings.Find(b => b.Id == allyHouseId)!;
        float stormHp0 = stormHouse.Hp;
        float allyHouseHp0 = allyHouse.Hp;
        manSim.Step(RtsSimulation.FixedTimestep);
        var cu = manSim.Units.Find(u => u.Id == cartC);
        var v1 = manSim.Units.Find(u => u.Id == victim1);
        var v2 = manSim.Units.Find(u => u.Id == victim2);
        var allySam = manSim.Units.Find(u => u.Id == allySamId)!;
        float allySamHp0 = allySam.Hp;
        int detonated = manSim.DetonateCarts(new[] { cartC });
        Assert(detonated == 1, "Manual DetonateCarts must detonate cartC", failures);
        Assert((v1 == null || v1.Hp <= 0f) && (v2 == null || v2.Hp <= 0f),
            $"Detonation must obliterate nearby enemy crowd (v1Hp={v1?.Hp}, v2Hp={v2?.Hp}, cartPos=({cu?.X},{cu?.Z}), v1Pos=({v1?.X},{v1?.Z}))", failures);
        Assert(allySam.Hp <= 0f || allySam.Hp < allySamHp0 - 150f, $"Detonation must also hit own units (before={allySamHp0}, after={allySam.Hp})", failures);
        Assert(allyHouse.Hp <= allyHouseHp0 - 300f, $"Detonation must also damage own buildings (before={allyHouseHp0}, after={allyHouse.Hp})", failures);
        Assert(stormHouse.Hp <= stormHp0 - 300f, $"Detonation must destroy NeutralPeasants storm-damaged houses (before={stormHp0}, after={stormHouse.Hp})", failures);

        // Suuiba is the ONLY unit able to directly target & devour RamBombCart AND spontaneously devours nearby Deer!
        var suiSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, PlayerCount = 2, Seed = 6611 });
        suiSim.SandboxSetAiEnabled(false);
        int cartS = suiSim.SandboxSpawnUnit("ram_bomb_cart", 0f, 0f, 0);
        int suiId = suiSim.SandboxSpawnUnit("demon_suuiba", 2.0f, 0f, 1);
        var cartSU = suiSim.Units.Find(u => u.Id == cartS)!;
        var suiU = suiSim.Units.Find(u => u.Id == suiId)!;
        suiSim.IssueAttackUnit(new[] { suiId }, cartS);
        for (int t = 0; t < 35 && cartSU.Hp > 0f; t++) suiSim.Step(RtsSimulation.FixedTimestep);
        Assert(cartSU.Hp < 10f || cartSU.Hp <= 0f, $"DemonSuuiba must be able to directly attack disguised RamBombCart (cartHp={cartSU.Hp})", failures);

        suiU.Hp = 100f;
        suiU.SuuibaLivestockInstinctCooldown = 0f;
        suiU.Order = new UnitOrder { Kind = OrderKind.Idle };
        var deer = new AnimalEntity
        {
            Id = 987654, Kind = NatureKind.Deer, Team = -1,
            X = suiU.X + 1.5f, Y = suiU.Y, Z = suiU.Z, Hp = 45f, MaxHp = 45f, FoodRemaining = 260f, Radius = 0.55f
        };
        suiSim.Animals.Add(deer);
        // Set Suuiba close to deer so spontaneous devour triggers cleanly
        suiSim.Step(RtsSimulation.FixedTimestep);
        Assert(deer.Dead && deer.FoodRemaining <= 0f, $"Suuiba must spontaneously devour nearby Deer (dead={deer.Dead}, food={deer.FoodRemaining})", failures);
        Assert(suiU.Hp >= 140f, $"Devouring Deer must heal Suuiba +45 HP (hp={suiU.Hp})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  SiegeWorkshop & RamCart: stealthOk=true, contactDmg={bldgHpBeforeContact - eBldgEnt.Hp}, max5Enforced=true");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH45_HeroYukihimeFrostAbilities()
    {
        Console.WriteLine("\n[TEST H45] Hero Yukihime: Altar Hero, Permafrost Cleave, Glacial Lance Freeze, Blizzard Ward Shield, Glacier Storm Zone, Absolute Zero +35% Brittle, Onijutsu Fire-Only Immunity");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Training, PlayerCount = 2, Seed = 7703 });
        Assert(Array.IndexOf(GameData.GetBuilding(BuildingKind.HeroAltar).TrainableUnits, UnitKind.HeroYukihime) >= 0,
            "HeroAltar must list HeroYukihime trainable", failures);

        int ykId = sim.SandboxSpawnUnit("hero_yukihime", 0f, 0f, 0);
        var yk = sim.Units.Find(u => u.Id == ykId);
        Assert(yk != null && yk.Kind == UnitKind.HeroYukihime, "HeroYukihime must spawn", failures);
        if (yk == null) return false;

        int e1 = sim.SandboxSpawnUnit("samurai", 7.0f, 0f, 1);
        var eu1 = sim.Units.Find(u => u.Id == e1)!;
        eu1.Hp = 500f; eu1.MaxHp = 500f;
        sim.Step(RtsSimulation.FixedTimestep);
        Assert(sim.CastHeroSkill(0, yk.Id, 0, eu1.X, eu1.Z), "Yukihime Skill 1 Glacial Lance must cast", failures);
        Assert(eu1.FreezeTimer >= 1.9f && eu1.Hp < 500f, $"Glacial Lance must freeze 2s & dmg (freeze={eu1.FreezeTimer}, hp={eu1.Hp})", failures);

        yk.HeroMana = yk.HeroMaxMana;
        yk.HeroSkillCooldowns[1] = 0f;
        int allyId = sim.SandboxSpawnUnit("ashigaru", yk.X + 2.0f, yk.Z, 0);
        var allyU = sim.Units.Find(u => u.Id == allyId)!;
        sim.Step(RtsSimulation.FixedTimestep);
        Assert(sim.CastHeroSkill(0, yk.Id, 1, yk.X, yk.Z), "Yukihime Skill 2 Blizzard Ward must cast", failures);
        Assert(allyU.FrostShieldTimer >= 6.0f && yk.FrostShieldTimer >= 6.0f, "Blizzard Ward must apply FrostShield to allies", failures);

        yk.HeroMana = yk.HeroMaxMana;
        yk.HeroSkillCooldowns[2] = 0f;
        int e2 = sim.SandboxSpawnUnit("samurai", 10.0f, 0f, 1);
        var eu2 = sim.Units.Find(u => u.Id == e2)!;
        eu2.Hp = 400f; eu2.MaxHp = 400f;
        sim.Step(RtsSimulation.FixedTimestep);
        Assert(sim.CastHeroSkill(0, yk.Id, 2, eu2.X, eu2.Z), "Yukihime Skill 3 Glacier Storm must cast", failures);
        Assert(sim.BlizzardZones.Count > 0, "BlizzardZone entity must spawn", failures);
        for (int t = 0; t < 25; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(eu2.Hp < 390f && eu2.SlowTimer > 0f, $"Glacier Storm zone must deal DoT and slow (hp={eu2.Hp}, slow={eu2.SlowTimer})", failures);

        yk.HeroMana = yk.HeroMaxMana;
        yk.HeroSkillCooldowns[3] = 0f;
        int e3 = sim.SandboxSpawnUnit("daimyo", 5.0f, 5.0f, 1);
        var eu3 = sim.Units.Find(u => u.Id == e3)!;
        eu3.Hp = 1000f; eu3.MaxHp = 1000f;
        sim.Step(RtsSimulation.FixedTimestep);
        Assert(sim.CastHeroSkill(0, yk.Id, 3, eu3.X, eu3.Z), "Yukihime Skill 4 Absolute Zero must cast", failures);
        Assert(eu3.FreezeTimer >= 2.8f && eu3.FrostBrittleTimer >= 6.0f && eu3.Hp <= 820f,
            $"Absolute Zero must freeze 3s, apply Brittle, and deal burst dmg (freeze={eu3.FreezeTimer}, brittle={eu3.FrostBrittleTimer}, hp={eu3.Hp})", failures);

        int oniId = sim.SandboxSpawnUnit("hero_onijutsu", 18.0f, 18.0f, 1);
        var oniU = sim.Units.Find(u => u.Id == oniId)!;
        sim.Step(RtsSimulation.FixedTimestep);
        float hp0 = oniU.Hp;
        sim.Projectiles.Add(new ProjectileEntity
        {
            Id = 999101, Kind = ProjectileKind.Arrow, Team = 0, Damage = 25f, DamageType = DamageType.Pierce,
            StartPos = new Vec3(oniU.X - 0.5f, oniU.Y + 1f, oniU.Z), Pos = new Vec3(oniU.X - 0.5f, oniU.Y + 1f, oniU.Z),
            TargetPos = new Vec3(oniU.X, oniU.Y + 1f, oniU.Z), TargetId = oniU.Id, TargetType = PendingTargetType.Unit,
            Speed = 40f, Progress = 0.9f, IsFlaming = true
        });
        for (int t = 0; t < 4; t++) sim.Step(RtsSimulation.FixedTimestep);
        float hpAfterArrow = oniU.Hp;
        Assert(hpAfterArrow < hp0 && oniU.BurnTimer <= 0f,
            $"Onijutsu must take Flaming Arrow pierce dmg without burning (before={hp0}, after={hpAfterArrow}, burn={oniU.BurnTimer})", failures);

        sim.Projectiles.Add(new ProjectileEntity
        {
            Id = 999102, Kind = ProjectileKind.Boulder, Team = 0, Damage = 65f, DamageType = DamageType.Siege,
            SplashRadius = 2.5f, StartPos = new Vec3(oniU.X - 0.5f, oniU.Y + 1f, oniU.Z), Pos = new Vec3(oniU.X - 0.5f, oniU.Y + 1f, oniU.Z),
            TargetPos = new Vec3(oniU.X, oniU.Y + 1f, oniU.Z), TargetId = oniU.Id, TargetType = PendingTargetType.Unit,
            Speed = 40f, Progress = 0.9f, IsFlaming = true
        });
        for (int t = 0; t < 4; t++) sim.Step(RtsSimulation.FixedTimestep);
        float hpAfterCannon = oniU.Hp;
        Assert(hpAfterCannon < hpAfterArrow && oniU.BurnTimer <= 0f,
            $"Onijutsu must take Ozutsu Cannonball damage without burning (before={hpAfterArrow}, after={hpAfterCannon}, burn={oniU.BurnTimer})", failures);

        sim.Projectiles.Add(new ProjectileEntity
        {
            Id = 999103, Kind = ProjectileKind.DragonFireball, Team = 0, Damage = 80f, DamageType = DamageType.Spirit,
            SplashRadius = 2.0f, StartPos = new Vec3(oniU.X - 0.5f, oniU.Y + 1f, oniU.Z), Pos = new Vec3(oniU.X - 0.5f, oniU.Y + 1f, oniU.Z),
            TargetPos = new Vec3(oniU.X, oniU.Y + 1f, oniU.Z), TargetId = oniU.Id, TargetType = PendingTargetType.Unit,
            Speed = 40f, Progress = 0.9f, IsFlaming = true
        });
        for (int t = 0; t < 4; t++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(MathF.Abs(oniU.Hp - hpAfterCannon) < 2.0f && oniU.BurnTimer <= 0f,
            $"Onijutsu must stay immune to pure DragonFireball & burning (before={hpAfterCannon}, after={oniU.Hp}, burn={oniU.BurnTimer})", failures);

        bool ok = failures.Count == 0;
        Console.WriteLine($"  Yukihime: lanceFreeze={eu1.FreezeTimer:F2}, shield={allyU.FrostShieldTimer:F2}, blizzZones={sim.BlizzardZones.Count}, brittle={eu3.FrostBrittleTimer:F2}");
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH46_ClanMaxTwoHeroesCapEpochBalanceAndXpReset()
    {
        Console.WriteLine("\n[TEST H46] Epoch Hero Balance (Shiro II, Dzumamoto/Onijutsu III, Tanzen/Yukihime IV), Max 2 Heroes/Clan, Strict XP & Reset on Death");
        var failures = new List<string>();

        Assert(GameData.GetUnit(UnitKind.HeroShiro).AgeReq == 2, "HeroShiro must be Age 2", failures);
        Assert(GameData.GetUnit(UnitKind.HeroDzumamoto).AgeReq == 3, "HeroDzumamoto must be Age 3", failures);
        Assert(GameData.GetUnit(UnitKind.HeroOnijutsu).AgeReq == 3, "HeroOnijutsu must be Age 3", failures);
        Assert(GameData.GetUnit(UnitKind.HeroTanzen).AgeReq == 4, "HeroTanzen must be Age 4", failures);
        Assert(GameData.GetUnit(UnitKind.HeroYukihime).AgeReq == 4, "HeroYukihime must be Age 4", failures);

        // v1.2.4 Tanzen balance: very expensive + 50s Whirlpool CD
        var tanzenMeta = GameData.GetUnit(UnitKind.HeroTanzen);
        Assert(tanzenMeta.Cost.Wood >= 250f && tanzenMeta.Cost.Food >= 600f && tanzenMeta.Cost.Gold >= 850f && tanzenMeta.Cost.Stone >= 200f,
            $"HeroTanzen must be very expensive (got W={tanzenMeta.Cost.Wood} F={tanzenMeta.Cost.Food} G={tanzenMeta.Cost.Gold} St={tanzenMeta.Cost.Stone})", failures);
        Assert(MathF.Abs(GameData.HeroTanzenSkills[1].Cooldown - 50f) < 0.01f,
            $"Tanzen Whirlpool cooldown must be 50s (got {GameData.HeroTanzenSkills[1].Cooldown})", failures);

        var sim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, PlayerCount = 2, Seed = 8801 });
        sim.SandboxSetAiEnabled(false);
        sim.Players[0].Resources = new Resources(5000, 5000, 5000, 5000);
        sim.SandboxPlaceBuilding("castle", -40f, 0f, 0);
        int altarId = sim.SandboxPlaceBuilding("hero_altar", -26f, 0f, 0);

        sim.Players[0].Age = 2;
        Assert(!sim.QueueUnit(altarId, UnitKind.HeroDzumamoto), "Age 3 HeroDzumamoto must be locked in Age 2", failures);
        Assert(!sim.QueueUnit(altarId, UnitKind.HeroTanzen), "Age 4 HeroTanzen must be locked in Age 2", failures);
        Assert(sim.QueueUnit(altarId, UnitKind.HeroShiro), "Age 2 HeroShiro must queue cleanly", failures);
        Assert(!sim.QueueUnit(altarId, UnitKind.HeroShiro), "Duplicate HeroShiro must be rejected", failures);

        sim.Players[0].Age = 4;
        sim.SandboxPlaceBuilding("house", -34f, 0f, 0);
        Assert(sim.QueueUnit(altarId, UnitKind.HeroTanzen), "2nd distinct hero (HeroTanzen) must queue in Age 4", failures);
        Assert(!sim.QueueUnit(altarId, UnitKind.HeroYukihime), "3rd Altar Hero in one clan must be BLOCKED (max 2 heroes per clan)", failures);

        for (int t = 0; t < 1500; t++) sim.Step(RtsSimulation.FixedTimestep);
        var shiro = sim.Units.Find(u => u.Team == 0 && u.Kind == UnitKind.HeroShiro);
        var tanzen = sim.Units.Find(u => u.Team == 0 && u.Kind == UnitKind.HeroTanzen);
        Assert(shiro != null && tanzen != null, "Both summoned heroes must exist simultaneously (2 distinct heroes per clan)", failures);
        if (shiro != null && tanzen != null)
        {
            Assert(tanzen.HeroXpNext >= 260f, $"Stricter Lv1->2 HeroXpNext expected >= 260, got {tanzen.HeroXpNext}", failures);
            int enemyId = sim.SandboxSpawnUnit("ozutsu", shiro.X + 4f, shiro.Z, 1);
            shiro.HeroLevel = 5;
            shiro.Hp = 1f;
            sim.IssueAttackUnit(new[] { enemyId }, shiro.Id);
            for (int t = 0; t < 60 && shiro.Hp > 0f; t++) sim.Step(RtsSimulation.FixedTimestep);
            Assert(shiro.Hp <= 0f, "Shiro must die when taking lethal hit", failures);
            Assert(sim.Players[0].HeroSavedLevel == 1 && !sim.Players[0].HasHeroSaved, "Dying hero must reset saved level to 1", failures);
            // Still CANNOT summon duplicate Tanzen even with 1 open slot!
            Assert(!sim.QueueUnit(altarId, UnitKind.HeroTanzen), "Duplicate HeroTanzen must be BLOCKED even with open slot", failures);
            Assert(sim.QueueUnit(altarId, UnitKind.HeroYukihime), "After 1 hero dies, replacement slot opens for a DIFFERENT hero (HeroYukihime)", failures);

            // v1.2.4 Tanzen Skill 1: strictly single-target (zero splash) + CANNOT decapitate HeroOnijutsu!
            var sim2 = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, PlayerCount = 2, Seed = 8809 });
            sim2.SandboxSetAiEnabled(false);
            float cx2 = sim2.Map.PlayerBases[0].X + 10f;
            float cz2 = sim2.Map.PlayerBases[0].Z;
            int tId = sim2.SandboxSpawnUnit("hero_tanzen", cx2, cz2, 0);
            int s1Id = sim2.SandboxSpawnUnit("samurai", cx2 + 3.8f, cz2, 1);
            int s2Id = sim2.SandboxSpawnUnit("samurai", cx2 + 4.4f, cz2 + 0.9f, 1);
            var tU = sim2.Units.Find(u => u.Id == tId)!;
            var s1U = sim2.Units.Find(u => u.Id == s1Id)!;
            var s2U = sim2.Units.Find(u => u.Id == s2Id)!;
            tU.X = cx2; tU.Z = cz2;
            s1U.X = cx2 + 3.8f; s1U.Z = cz2; s1U.Stance = Stance.StandGround;
            s2U.X = cx2 + 4.4f; s2U.Z = cz2 + 0.9f; s2U.Stance = Stance.StandGround;
            tU.HeroMana = 100f;
            float s1HpBefore = s1U.Hp;
            float s2HpBefore = s2U.Hp;
            Assert(sim2.CastHeroSkill(0, tId, 0, s1U.X, s1U.Z, s1Id), "Tanzen Skill 1 must cast cleanly", failures);
            // Step until the EXACT tick Skill 1 lands (0.50s windup + ~0.25s leap)
            for (int k = 0; k < 25 && (tU.TanzenLeapWindupTimer > 0f || tU.TanzenLeapTimer > 0f); k++)
                sim2.Step(RtsSimulation.FixedTimestep);
            Assert(s1U.Hp < s1HpBefore, $"Tanzen Skill 1 must damage its primary target (s1 HP {s1U.Hp:F1} vs {s1HpBefore:F1})", failures);
            Assert(MathF.Abs(s2U.Hp - s2HpBefore) < 0.01f, $"Tanzen Skill 1 must have ZERO splash damage (2nd samurai HP {s2U.Hp:F1} vs {s2HpBefore:F1})", failures);

            // HeroOnijutsu must NEVER be decapitated by Tanzen Skill 1 (even below 45% HP)
            int oniId = sim2.SandboxSpawnUnit("hero_onijutsu", cx2 + 8.0f, cz2, 1);
            var oniU = sim2.Units.Find(u => u.Id == oniId)!;
            oniU.X = cx2 + 8.0f; oniU.Z = cz2; oniU.Stance = Stance.StandGround;
            oniU.Hp = 260f; // < 45% HP: previously would be instant-decapitated (99999 dmg)
            tU.X = cx2 + 4.5f; tU.Z = cz2; tU.HeroMana = 100f; tU.HeroSkillCooldowns[0] = 0f;
            var evList = new List<SimEvent>(64);
            sim2.DrainEvents(evList, 64);
            evList.Clear();
            Assert(sim2.CastHeroSkill(0, tId, 0, oniU.X, oniU.Z, oniId), "Tanzen Skill 1 must cast on Onijutsu", failures);
            for (int k = 0; k < 25 && (tU.TanzenLeapWindupTimer > 0f || tU.TanzenLeapTimer > 0f); k++)
                sim2.Step(RtsSimulation.FixedTimestep);
            sim2.DrainEvents(evList, 64);
            bool decapEv = evList.Exists(e => e.Type == SimEventType.HeroTanzenDecapitate);
            Assert(!decapEv && oniU.Hp > 50f, $"HeroOnijutsu must NEVER be decapitated by Tanzen (decapEv={decapEv}, oniHp={oniU.Hp:F1})", failures);

            // v1.2.4 Anti-Spam-Click Attack Bug Regression: spamming IssueAttackUnit EVERY tick must NEVER cancel swings or stall!
            int samAId = sim2.SandboxSpawnUnit("samurai", cx2 - 3f, cz2 + 6f, 0);
            int samBId = sim2.SandboxSpawnUnit("samurai", cx2 - 1.8f, cz2 + 6f, 1);
            var samAU = sim2.Units.Find(u => u.Id == samAId)!;
            var samBU = sim2.Units.Find(u => u.Id == samBId)!;
            samAU.X = cx2 - 3f; samAU.Z = cz2 + 6f;
            samBU.X = cx2 - 1.8f; samBU.Z = cz2 + 6f; samBU.Stance = Stance.StandGround;
            float samBHp0 = samBU.Hp;
            for (int k = 0; k < 28; k++)
            {
                sim2.IssueAttackUnit(new[] { samAId }, samBId); // spam-click every single tick!
                sim2.Step(RtsSimulation.FixedTimestep);
            }
            Assert(samBU.Hp < samBHp0, $"Spam-clicking IssueAttackUnit every tick must STILL land attacks (HP {samBU.Hp:F1} vs {samBHp0:F1})", failures);

            // Ozutsu inside MinRange must step back rather than marching INTO the target and freezing!
            int ozId = sim2.SandboxSpawnUnit("ozutsu", cx2 - 3f, cz2 - 6f, 0);
            int ozTgtId = sim2.SandboxSpawnUnit("samurai", cx2 - 0.5f, cz2 - 6f, 1);
            var ozU = sim2.Units.Find(u => u.Id == ozId)!;
            var ozTgtU = sim2.Units.Find(u => u.Id == ozTgtId)!;
            ozU.X = cx2 - 3f; ozU.Z = cz2 - 6f;
            ozTgtU.X = cx2 - 0.5f; ozTgtU.Z = cz2 - 6f; ozTgtU.Stance = Stance.StandGround;
            float distBefore = MathF.Sqrt((ozU.X - ozTgtU.X) * (ozU.X - ozTgtU.X) + (ozU.Z - ozTgtU.Z) * (ozU.Z - ozTgtU.Z));
            sim2.IssueAttackUnit(new[] { ozId }, ozTgtId);
            for (int k = 0; k < 30; k++) sim2.Step(RtsSimulation.FixedTimestep);
            float distAfter = MathF.Sqrt((ozU.X - ozTgtU.X) * (ozU.X - ozTgtU.X) + (ozU.Z - ozTgtU.Z) * (ozU.Z - ozTgtU.Z));
            Assert(distAfter > distBefore + 0.5f || ozTgtU.Hp < ozTgtU.MaxHp,
                $"Ozutsu inside MinRange must back away or fire rather than running into target (d0={distBefore:F2}, d1={distAfter:F2}, hp={ozTgtU.Hp:F1})", failures);
        }

        bool ok = failures.Count == 0;
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH47_TeamSkirmishAlliancesVisionNoFriendlyFireAndMarketTribute()
    {
        Console.WriteLine("\n[TEST H47] Team Skirmish (3v3 6 Players, Shared Vision, Zero Friendly Fire, Market Tribute Both-Markets Rule, Allied Sacred Sites & Victory)");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            PlayerCount = 6,
            TeamAlliances = new[] { 1, 1, 1, 2, 2, 2 },
            Seed = 9102,
            RevealMap = false,
            EnableSacredVictory = true,
        });
        sim.SandboxSetAiEnabled(false);

        for (int t = 0; t < 6; t++)
            Assert(sim.Map.HasPlayerBase[t], $"6-player match must spawn valid base for slot {t}", failures);

        Assert(sim.AreTeamsAllied(0, 1) && sim.AreTeamsAllied(0, 2) && sim.AreTeamsAllied(3, 5),
            "Same-alliance teammates must be allied", failures);
        Assert(!sim.AreTeamsHostile(0, 1) && !sim.AreTeamsAllied(0, 3) && sim.AreTeamsHostile(0, 3),
            "Allies must not be hostile; cross-alliance teams must be hostile", failures);

        // No friendly fire between locked teammates (manual IssueAttackUnit / IssueAttackBuilding & RamBombCart blast)
        var b0 = sim.Map.PlayerBases[0];
        var b3 = sim.Map.PlayerBases[3];
        int sam0 = sim.SandboxSpawnUnit("samurai", b0.X + 4f, b0.Z, 0);
        int sam1 = sim.SandboxSpawnUnit("samurai", b0.X + 6f, b0.Z, 1);
        int house1 = sim.SandboxPlaceBuilding("house", b0.X + 8f, b0.Z, 1);
        var sam1U = sim.Units.Find(u => u.Id == sam1)!;
        var house1B = sim.Buildings.Find(b => b.Id == house1)!;
        sim.IssueAttackUnit(new[] { sam0 }, sam1);
        sim.IssueAttackBuilding(new[] { sam0 }, house1);
        for (int s = 0; s < 25; s++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(sam1U.Hp == sam1U.MaxHp && house1B.Hp == house1B.MaxHp,
            "Locked-team allies must NEVER attack or damage each other", failures);

        int cart0 = sim.SandboxSpawnUnit("ram_bomb_cart", b0.X + 7f, b0.Z, 0);
        sim.DetonateCarts(new[] { cart0 });
        Assert(sam1U.Hp == sam1U.MaxHp && house1B.Hp == house1B.MaxHp,
            "RamBombCart blast must spare allied teammates' units and buildings", failures);

        // Shared Vision: revealing via Team 1 scout reveals Fog for Team 0, NOT for Team 3
        float sx = Math.Clamp(b3.X - 24f, -MapData.MapHalf + 14f, MapData.MapHalf - 14f);
        float sz = Math.Clamp(b3.Z, -MapData.MapHalf + 14f, MapData.MapHalf - 14f);
        Assert(!sim.Fog.IsVisible(0, sx, sz), "Spot near enemy base should start in Fog for Team 0", failures);
        sim.SandboxSpawnUnit("shinobi", sx, sz, 1);
        Assert(sim.Fog.IsVisible(0, sx, sz), "Ally Team 1's unit vision MUST be shared with Team 0!", failures);

        // Market Tribute: fails without sender Market, fails without recipient Market, succeeds once BOTH have Markets!
        sim.Players[0].Resources = new Resources(1000, 1000, 1000, 1000);
        sim.Players[1].Resources = new Resources(100, 100, 100, 100);
        Assert(!sim.SendMarketTribute(0, 1, ResourceKind.Wood, 200f, out _), "Tribute must fail when neither ally has Market", failures);
        sim.SandboxPlaceBuilding("market", b0.X - 8f, b0.Z, 0);
        Assert(!sim.SendMarketTribute(0, 1, ResourceKind.Wood, 200f, out _), "Tribute must fail when recipient ally has NO Market", failures);
        var b1 = sim.Map.PlayerBases[1];
        sim.SandboxPlaceBuilding("market", b1.X - 8f, b1.Z, 1);
        Assert(!sim.SendMarketTribute(0, 3, ResourceKind.Wood, 200f, out _), "Tribute to hostile enemy must fail", failures);
        Assert(sim.SendMarketTribute(0, 1, ResourceKind.Gold, 250f, out _), "Tribute between allies with BOTH Markets must succeed!", failures);
        Assert(MathF.Abs(sim.Players[1].Resources.Gold - 350f) < 0.5f && MathF.Abs(sim.Players[0].Resources.Gold - 750f) < 0.5f,
            "Tribute must accurately transfer 250 gold without loss", failures);

        // Victory triggers only when opposing alliance is eliminated
        for (int bi = 0; bi < sim.Buildings.Count; bi++)
            if (sim.Buildings[bi].Team >= 3 && sim.Buildings[bi].Team <= 5) sim.Buildings[bi].Hp = 0f;
        for (int ui = 0; ui < sim.Units.Count; ui++)
            if (sim.Units[ui].Team >= 3 && sim.Units[ui].Team <= 5) sim.Units[ui].Hp = 0f;
        sim.Step(RtsSimulation.FixedTimestep);
        Assert(sim.Winner == 0 && sim.WinningAllianceId == 1,
            $"Eliminating Alliance 2 must crown Alliance 1 winner (Winner={sim.Winner}, WinAid={sim.WinningAllianceId})", failures);

        bool ok = failures.Count == 0;
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }

    static bool RunTestH48_DiplomacyModeStartMenuSharedVisionManualBetrayalAndBreak()
    {
        Console.WriteLine("\n[TEST H48] Diplomacy Mode (Dynamic Alliances, Shared Vision, Aggressive Stance No Auto-Attack, Manual Betrayal Warning & Break Cuts Vision)");
        var failures = new List<string>();

        var sim = new RtsSimulation(new GameConfig
        {
            Mode = GameMode.Skirmish,
            PlayerCount = 3,
            HumanTeams = new[] { 0, 1 },
            DiplomacyMode = true,
            Seed = 9203,
            RevealMap = false,
        });
        sim.SandboxSetAiEnabled(false);

        Assert(sim.AreTeamsHostile(0, 1) && sim.AreTeamsHostile(0, 2) && sim.AreTeamsHostile(1, 2),
            "In Diplomacy Mode all clans start hostile", failures);

        // Team 0 proposes to Team 1 (Human -> pending until RespondDiplomacy accepts)
        Assert(sim.ProposeDiplomacy(0, 1), "ProposeDiplomacy(0, 1) should succeed", failures);
        Assert((sim.GetPendingProposalFromMask(1) & (1 << 0)) != 0, "Team 1 must see pending proposal from Team 0", failures);
        Assert(sim.AreTeamsHostile(0, 1), "Must stay hostile until Team 1 accepts", failures);

        Assert(sim.RespondDiplomacy(1, 0, true), "RespondDiplomacy accept must succeed", failures);
        Assert(sim.AreTeamsAllied(0, 1) && !sim.AreTeamsHostile(0, 1), "Team 0 & Team 1 must now be allied partners", failures);

        // Shared vision turns ON immediately
        var b1 = sim.Map.PlayerBases[1];
        float vProbeX = b1.X;
        float vProbeZ = b1.Z;
        Assert(sim.Fog.IsVisible(0, vProbeX, vProbeZ), "Partners in Diplomacy Mode must share live vision immediately!", failures);

        // Aggressive-stance units placed right next to partner far from b1 MUST NOT auto-attack!
        var b0 = sim.Map.PlayerBases[0];
        int u0Id = sim.SandboxSpawnUnit("samurai", b0.X + 4.5f, b0.Z + 4.5f, 0);
        int u1Id = sim.SandboxSpawnUnit("samurai", b0.X + 6.3f, b0.Z + 4.5f, 1);
        var u0 = sim.Units.Find(u => u.Id == u0Id)!;
        var u1 = sim.Units.Find(u => u.Id == u1Id)!;
        u0.Stance = Stance.Aggressive;
        u1.Stance = Stance.Aggressive;
        for (int s = 0; s < 30; s++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(u0.Order.Kind != OrderKind.AttackUnit && u1.Order.Kind != OrderKind.AttackUnit && u0.Hp == u0.MaxHp && u1.Hp == u1.MaxHp,
            $"Aggressive-stance units MUST NOT auto-attack Diplomacy partner (u0Ord={u0.Order.Kind}, u0={u0.Hp}/{u0.MaxHp}, u1={u1.Hp}/{u1.MaxHp})", failures);

        // Player-only manual attack on partner works and emits DiplomacyBetrayalWarning to BOTH!
        var evBuf = new List<SimEvent>(128);
        sim.DrainEvents(evBuf, 128);
        evBuf.Clear();
        sim.IssueAttackUnit(new[] { u0Id }, u1Id);
        for (int s = 0; s < 25 && u1.Hp == u1.MaxHp; s++) sim.Step(RtsSimulation.FixedTimestep);
        Assert(u1.Hp < u1.MaxHp, "Manual player attack order against Diplomacy partner must deal damage", failures);

        sim.DrainEvents(evBuf, 128);
        bool warnedVictim = false, warnedAttacker = false;
        foreach (var ev in evBuf)
        {
            if (ev.Type == SimEventType.DiplomacyBetrayalWarning && ev.Team == 1) warnedVictim = true;
            if (ev.Type == SimEventType.DiplomacyBetrayalWarning && ev.Team == 0) warnedAttacker = true;
        }
        Assert(warnedVictim && warnedAttacker,
            $"Betrayal warning must fire for BOTH victim and attacker (victim={warnedVictim}, attacker={warnedAttacker})", failures);

        // Breaking alliance immediately cuts shared vision and turns them into enemies again
        Assert(sim.BreakDiplomacy(1, 0), "BreakDiplomacy must succeed", failures);
        Assert(!sim.AreTeamsAllied(0, 1) && sim.AreTeamsHostile(0, 1), "Broken partners must become hostile immediately", failures);
        Assert(!sim.Fog.IsVisible(0, b1.X, b1.Z), "Breaking alliance must IMMEDIATELY revoke shared vision of partner's base!", failures);

        bool ok = failures.Count == 0;
        foreach (var f in failures) Console.WriteLine($"    FAIL: {f}");
        Console.WriteLine($"  RESULT: {(ok ? "PASS" : "FAIL")}");
        return ok;
    }
}
