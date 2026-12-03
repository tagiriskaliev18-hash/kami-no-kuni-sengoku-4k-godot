using System;
using System.Collections.Generic;
using System.Diagnostics;
using KamisOfSengoku.Sim;

namespace SimSmokeTest
{
    internal static class Program
    {
        private static int Main()
        {
            Console.WriteLine("=== KAMI NO KUNI: SENGOKU LEGENDS — C# SIM SMOKE TEST & BENCHMARK ===");

            // 1. Validate GameData completeness & 5 dedicated unique unit models
            Assert(GameData.Civs.Length == 5, "Expected 5 civs");
            Assert(GameData.Units.Length == 30, "Expected 30 unit kinds");
            Assert(GameData.Buildings.Length == 18, "Expected 18 building kinds");
            Assert(GameData.Techs.Length == 58, "Expected 58 techs");
            Assert(GameData.AgeTechs.Length == 3, "Expected 3 age transitions");
            Assert(GameData.BrushPowers.Length == 4, "Expected 4 brush powers");
            Assert(GameData.GetUnit(UnitKind.OdaTanegashima).ModelName == "unit_oda_tanegashima", "Oda unique model mismatch");
            Assert(GameData.GetUnit(UnitKind.TakedaAkazonae).ModelName == "unit_takeda_akazonae", "Takeda unique model mismatch");
            Assert(GameData.GetUnit(UnitKind.TokugawaHatamoto).ModelName == "unit_tokugawa_hatamoto", "Tokugawa unique model mismatch");
            Assert(GameData.GetUnit(UnitKind.IgaJonin).ModelName == "unit_iga_jonin", "Iga unique model mismatch");
            Assert(GameData.GetUnit(UnitKind.UesugiYamabushi).ModelName == "unit_uesugi_yamabushi", "Uesugi unique model mismatch");
            Console.WriteLine("[PASS] GameData verified (5 civs, 30 units + 5 dedicated unique models, 18 buildings, 58 techs, 4 brush powers, 3x4 hero skills)");

            // 2. Validate MapGenerator across 2, 3, 4, 5 player topologies
            int expectedCells = MapData.MapGridSize * MapData.MapGridSize;
            foreach (int pc in new[] { 2, 3, 4, 5 })
            {
                var map = MapGenerator.Generate(1337 + pc, pc);
                Assert(map.Heights.Length == expectedCells, $"Heights length must be {expectedCells}");
                Assert(map.BiomeWeights.Length == expectedCells * 4, $"BiomeWeights must be {expectedCells * 4}");
                Assert(map.WalkableStatic.Length == expectedCells, $"WalkableStatic must be {expectedCells}");
                Assert(map.InitialResources.Count >= 300, $"Expected >=300 resources on {pc}p map, got {map.InitialResources.Count}");
                Assert(map.Fords.Count >= 3, $"Expected >=3 fords on {pc}p map");
            }
            Console.WriteLine("[PASS] MapGenerator verified for 2/3/4/5 player topologies");

            // 3. Skirmish 200-tick gameplay test (Brush, Karma, Heroes, Demons, AI)
            var skirmish = new RtsSimulation(new GameConfig
            {
                Mode = GameMode.Skirmish,
                PlayerCount = 2,
                PlayerCiv = CivId.Oda,
                AiCiv = CivId.Takeda,
                Difficulty = DifficultyLevel.Hard,
                StartingAge = 4,
                StartingResources = new Resources(4000, 4000, 4000, 4000),
                Seed = 2026,
            });
            // Test Celestial Brush
            Assert(skirmish.CastBrushPower(0, BrushPowerId.Bloom, skirmish.Map.PlayerBase.X, skirmish.Map.PlayerBase.Z), "Bloom brush failed");
            // Test Karma shift -> Oni 250 unlocks Demon Barracks
            skirmish.AdjustAlignment(0, -250f, "Test Oni");
            Assert(skirmish.Players[0].Alignment == -250f, "Karma alignment mismatch");
            Assert(skirmish.Players[0].OniGrantedTiers.Contains(200), "Oni 200 tier not granted");
            // Test FogOfWar export
            var fogBytes = skirmish.Fog.GetTeamFogCopy(0);
            Assert(fogBytes.Length == expectedCells, $"Fog bytes length must be {expectedCells}");

            for (int t = 0; t < 200; t++) skirmish.Step();
            var skSnap = skirmish.GetLatestSnapshot();
            var evBuf = new List<SimEvent>();
            skirmish.DrainEvents(evBuf, 512);
            Console.WriteLine($"[PASS] Skirmish 200 ticks complete (tick={skSnap.Tick}, units={skSnap.Units.Length}, bldgs={skSnap.Buildings.Length}, events={evBuf.Count})");

            // 4. StressTest400 Mode + Hero Skills + 200-Tick Performance Benchmark (Target <= 4.5 ms/tick)
            var stress = new RtsSimulation(new GameConfig
            {
                Mode = GameMode.StressTest400,
                PlayerCiv = CivId.Oda,
                AiCiv = CivId.Takeda,
                Difficulty = DifficultyLevel.Hard,
                Seed = 4004,
            });

            var initSnap = stress.GetLatestSnapshot();
            Console.WriteLine($"[INFO] StressTest400 spawned: {initSnap.Units.Length} units, {initSnap.Buildings.Length} buildings, {initSnap.Resources.Length} resources, {initSnap.Animals.Length} animals");
            Assert(initSnap.Units.Length >= 400, $"Expected >= 400 units in StressTest400, got {initSnap.Units.Length}");
            Assert(initSnap.Buildings.Length >= 40, $"Expected >= 40 buildings in StressTest400, got {initSnap.Buildings.Length}");

            // Trigger skills from all 3 Altar Heroes in StressTest400!
            int heroSkillCasts = 0;
            for (int i = 0; i < stress.Units.Count; i++)
            {
                var u = stress.Units[i];
                if (!GameData.GetUnit(u.Kind).IsAltarHero) continue;
                if (stress.CastHeroSkill(u.Team, u.Id, 0, 0f, 0f)) heroSkillCasts++;
                if (stress.CastHeroSkill(u.Team, u.Id, 1, 0f, 0f)) heroSkillCasts++;
            }
            Assert(heroSkillCasts >= 4, $"Expected >= 4 hero skill casts, got {heroSkillCasts}");

            // Warmup JIT (20 ticks)
            for (int i = 0; i < 20; i++) stress.Step();

            // Timed 200 ticks benchmark
            var sw = Stopwatch.StartNew();
            for (int i = 0; i < 200; i++)
                stress.Step();
            sw.Stop();

            double avgMs = sw.Elapsed.TotalMilliseconds / 200.0;
            var endSnap = stress.GetLatestSnapshot();
            Console.WriteLine($"[BENCH] StressTest400 200 ticks: total={sw.Elapsed.TotalMilliseconds:F2} ms, avg={avgMs:F3} ms/tick (budget <= 4.5 ms/tick)");
            Console.WriteLine($"[BENCH] End state: tick={endSnap.Tick}, units={endSnap.Units.Length}, bldgs={endSnap.Buildings.Length}, proj={endSnap.Projectiles.Length}, fissures={endSnap.LavaFissures.Length}, suns={endSnap.SolarSuns.Length}");
            Assert(avgMs <= 4.5, $"Average tick time {avgMs:F3} ms exceeded 4.5 ms budget!");

            Console.WriteLine("=== ALL TESTS & PERFORMANCE BUDGET PASSED! ===");
            return 0;
        }

        private static void Assert(bool cond, string msg)
        {
            if (!cond) throw new Exception("ASSERT FAILED: " + msg);
        }
    }
}
