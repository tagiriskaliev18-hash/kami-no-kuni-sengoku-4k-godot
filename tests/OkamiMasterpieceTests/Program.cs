using System;
using System.Collections.Generic;
using KamisOfSengoku.Sim;

static class Program
{
    static int Main()
    {
        Console.WriteLine("=== OKAMI MASTERPIECE POLISH — C# TDD SUITE (H1..H5) ===");
        bool allPassed = true;

        allPassed &= RunTestH1_SunriseBrush();
        allPassed &= RunTestH2_SacredVictoryAscension();
        allPassed &= RunTestH3_FiniteRiceFields();
        allPassed &= RunTestH4_AbundantForests();
        allPassed &= RunTestH5_SnapshotParity();

        Console.WriteLine(allPassed
            ? "\nALL 5 OKAMI MASTERPIECE TDD SUITES PASSED!"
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
        Console.WriteLine("\n[TEST H2] SacredVictoryAscension (3 Torii, 180s Countdown, Contest Reset, Trickle, Training Guard)");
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
        });

        Assert(sim.SacredSites.Count == 3, $"SacredSites.Count={sim.SacredSites.Count} (expected 3)", failures);

        // Verify site spacing >= 22m apart and >= 26m from all player bases
        for (int i = 0; i < sim.SacredSites.Count; i++)
        {
            var a = sim.SacredSites[i];
            for (int j = i + 1; j < sim.SacredSites.Count; j++)
            {
                var b = sim.SacredSites[j];
                float d = MathF.Sqrt((a.X - b.X) * (a.X - b.X) + (a.Z - b.Z) * (a.Z - b.Z));
                Assert(d >= 22f, $"Site {i}-{j} dist={d:F1}m (expected >= 22m)", failures);
            }
            for (int t = 0; t < 2; t++)
            {
                var bp = sim.Map.PlayerBases[t];
                float db = MathF.Sqrt((a.X - bp.X) * (a.X - bp.X) + (a.Z - bp.Z) * (a.Z - bp.Z));
                Assert(db >= 26f, $"Site {i} dist from base {t}={db:F1}m (expected >= 26m)", failures);
            }
        }

        // Place 1 Team 0 Samurai directly inside each of the 3 sites (StandGround so they stay put)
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

        Assert(capturedCount == 3, $"SacredSiteCaptured events={capturedCount} (expected 3)", failures);
        Assert(sawStarted, "SacredVictoryStarted must fire once all 3 sites captured uncontested", failures);
        Assert(sim.SacredVictoryTeam == 0, $"SacredVictoryTeam={sim.SacredVictoryTeam} (expected 0)", failures);
        Assert(sim.SacredVictoryTimer >= 179.5f && sim.SacredVictoryTimer <= 180f,
            $"SacredVictoryTimer={sim.SacredVictoryTimer:F2} (expected ~180)", failures);

        // Verify passive trickle: +1.5 gold/s & +0.6 spirit/s per owned uncontested site (3 sites => +4.5 gold/s)
        sim.Players[0].Spirit = 10f;
        float goldBefore = sim.Players[0].Resources.Gold;
        float spiritBefore = sim.Players[0].Spirit;
        for (int t = 0; t < 20; t++) sim.Step(RtsSimulation.FixedTimestep); // 1.0s
        float goldGain = sim.Players[0].Resources.Gold - goldBefore;
        float spiritGain = sim.Players[0].Spirit - spiritBefore;
        Assert(goldGain >= 4.4f && goldGain <= 4.6f, $"1s Gold trickle from 3 sites={goldGain:F2} (expected 4.5)", failures);
        // Base spirit regen 1.5/s + TC 0.3/s + 3 sites * 0.6/s = 3.6/s
        Assert(spiritGain >= 3.2f, $"1s Spirit gain with 3 sites={spiritGain:F2} (expected >= 3.2)", failures);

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

        // Defeated team's lingering unit cannot hold or contest a Sacred Site + 3 sites exist on 2..5 player maps!
        var defeatSim = new RtsSimulation(new GameConfig { Mode = GameMode.Skirmish, Seed = 2026, PlayerCount = 3, HumanTeams = new[] { 0, 1, 2 } });
        Assert(defeatSim.SacredSites.Count == 3, $"3p SacredSites.Count={defeatSim.SacredSites.Count} (expected 3)", failures);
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
            Assert(mpSim.SacredSites.Count == 3, $"{pc}p map SacredSites.Count={mpSim.SacredSites.Count} (expected 3)", failures);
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

            // Construct both farms immediately for clean harvesting test
            farm1.IsConstructed = true; farm1.BuildProgress = 1f; farm1.Hp = farm1.MaxHp;
            farm2.IsConstructed = true; farm2.BuildProgress = 1f; farm2.Hp = farm2.MaxHp;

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
        Console.WriteLine("\n[TEST H4] AbundantForests (3 Seeds -> 620..880 Trees, 125 Wood/Tree, 0 Overlaps)");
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
            }

            Console.WriteLine($"  Seed={seed}: Trees={treeCount} (target 620..880), WrongAmount={wrongAmount}, BaseOverlaps={baseOverlaps}, BldgOverlaps={bldgOverlaps}");
            Assert(treeCount >= 620 && treeCount <= 880, $"Seed {seed}: treeCount={treeCount} outside [620, 880]", failures);
            Assert(wrongAmount == 0, $"Seed {seed}: {wrongAmount} trees did not have Amount == 125", failures);
            Assert(baseOverlaps == 0, $"Seed {seed}: {baseOverlaps} trees overlapped bases", failures);
            Assert(bldgOverlaps == 0, $"Seed {seed}: {bldgOverlaps} trees overlapped buildings", failures);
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

        Assert(clientState.SacredSites.Length == 3, $"Client SacredSites.Length={clientState.SacredSites.Length} (expected 3)", failures);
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
}
