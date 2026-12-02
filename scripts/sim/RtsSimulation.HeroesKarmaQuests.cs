using System;
using System.Collections.Generic;

namespace KamisOfSengoku.Sim
{
    public sealed partial class RtsSimulation
    {
        // =========================================================================
        // TREASURE SHRINES & YOKAI GUARDIANS
        // =========================================================================

        private void SpawnTreasuresAndGuardians()
        {
            var specs = new (TreasureKind kind, string name, string kanji, string desc, float gx, float gz, NatureKind[] guardians, Resources res, float spirit, UnitKind? unit, int unitCount)[]
            {
                (TreasureKind.ChestKoban, "Сундук Кобан", "小判箱", "Древняя казна: +260 золота и +100 дерева.", -24f, 28f, new[] { NatureKind.Kappa }, new Resources(100, 0, 260, 0), 0f, null, 0),
                (TreasureKind.SacredSakuraReliquary, "Реликварий Сакуры", "桜の社", "Священный ларец: +240 риса и +75 Духа.", -48f, 2f, new[] { NatureKind.Kitsune }, new Resources(0, 240, 0, 0), 75f, null, 0),
                (TreasureKind.ShogunArmory, "Арсенал Сёгуна", "武具庫", "Тайник с доспехами: +160 золота, +140 камня и 2 самурая.", 2f, -4f, new[] { NatureKind.Oni, NatureKind.Tengu }, new Resources(0, 0, 160, 140), 0f, UnitKind.Samurai, 2),
                (TreasureKind.KamiTalisman, "Алтарь Офуда", "御札壇", "Храм горных духов: +110 Духа и +180 золота.", 28f, 36f, new[] { NatureKind.Tengu }, new Resources(0, 0, 180, 0), 110f, null, 0),
                (TreasureKind.JadePagoda, "Нефритовая ступа", "翡翠塔", "Реликвия: +180 дерева, +180 риса и +180 золота.", -26f, -36f, new[] { NatureKind.Oni }, new Resources(180, 180, 180, 0), 0f, null, 0),
                (TreasureKind.ChestKoban, "Сокровищница у переправы", "秘宝蔵", "Клад речного стража: +220 золота, +120 камня, +50 Духа.", 26f, -26f, new[] { NatureKind.Kitsune, NatureKind.Kappa }, new Resources(0, 0, 220, 120), 50f, null, 0),
            };

            for (int idx = 0; idx < specs.Length; idx++)
            {
                var spec = specs[idx];
                float tx = spec.gx, tz = spec.gz;
                bool found = false;
                for (float rad = 0f; rad <= 22f && !found; rad += 2.5f)
                {
                    int steps = rad == 0f ? 1 : 12;
                    for (int s = 0; s < steps; s++)
                    {
                        float ang = (s / (float)steps) * MathF.PI * 2f + idx * 0.7f;
                        float cx = Math.Clamp(spec.gx + MathF.Cos(ang) * rad, -MapData.MapHalf + 10f, MapData.MapHalf - 10f);
                        float cz = Math.Clamp(spec.gz + MathF.Sin(ang) * rad, -MapData.MapHalf + 10f, MapData.MapHalf - 10f);
                        if (Map.IsWater(cx, cz) || Map.SampleHeight(cx, cz) < 0.35f || Map.SampleNormal(cx, cz).Y < 0.85f) continue;

                        bool clear = true;
                        for (int b = 0; b < Buildings.Count; b++)
                            if (Hypot(Buildings[b].X - cx, Buildings[b].Z - cz) < 11f) { clear = false; break; }
                        if (!clear) continue;
                        for (int r = 0; r < Resources.Count; r++)
                            if (Hypot(Resources[r].X - cx, Resources[r].Z - cz) < 3.6f) { clear = false; break; }
                        if (!clear) continue;
                        for (int t = 0; t < Treasures.Count; t++)
                            if (Hypot(Treasures[t].X - cx, Treasures[t].Z - cz) < 18f) { clear = false; break; }
                        if (clear) { tx = cx; tz = cz; found = true; break; }
                    }
                }
                if (!found) continue;

                var tr = new TreasureEntity
                {
                    Id = _nextId++, Kind = spec.kind, Name = spec.name, Kanji = spec.kanji, Description = spec.desc,
                    X = tx, Y = Map.SampleHeight(tx, tz), Z = tz, Rotation = (idx * 1.37f) % (MathF.PI * 2f),
                    Radius = 1.55f, RewardResources = spec.res, RewardSpirit = spec.spirit,
                    HasRewardUnit = spec.unit.HasValue, RewardUnit = spec.unit ?? UnitKind.Samurai, RewardUnitCount = spec.unitCount
                };

                for (int g = 0; g < spec.guardians.Length; g++)
                {
                    var gk = spec.guardians[g];
                    (float hp, float rad, float dmg, float range) = gk switch
                    {
                        NatureKind.Oni => (230f, 0.9f, 24f, 2.1f),
                        NatureKind.Tengu => (155f, 0.72f, 16f, 8.5f),
                        NatureKind.Kitsune => (140f, 0.68f, 15f, 9.2f),
                        _ => (135f, 0.65f, 16f, 1.85f),
                    };
                    float gAng = idx * 1.1f + g * 2.4f;
                    float gx = Math.Clamp(tx + MathF.Cos(gAng) * 2.8f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                    float gz = Math.Clamp(tz + MathF.Sin(gAng) * 2.8f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                    var guardian = new AnimalEntity
                    {
                        Id = _nextId++, Kind = gk, Team = -1, X = gx, Y = Map.SampleHeight(gx, gz), Z = gz,
                        Rotation = gAng + MathF.PI, Hp = hp, MaxHp = hp, Radius = rad,
                        IsHostile = true, IsMythic = true, TreasureId = tr.Id,
                        AttackDamage = dmg, AttackRange = range, HomePos = new Vec2(tx, tz)
                    };
                    Animals.Add(guardian);
                    _animalById[guardian.Id] = guardian;
                    tr.GuardianIds.Add(guardian.Id);
                }
                Treasures.Add(tr);
            }
        }

        // =========================================================================
        // DEMON BARRACKS DARK COVENANT & KITSUNE VS ONI KARMA
        // =========================================================================

        public bool HasDemonBarracks(int team)
        {
            for (int i = 0; i < Buildings.Count; i++)
                if (Buildings[i].Team == team && Buildings[i].Hp > 0f && Buildings[i].Kind == BuildingKind.DemonBarracks)
                    return true;
            return false;
        }

        private void EnforceDemonBarracksCovenant(int team)
        {
            // 1. Kill all clergy (sohei, yamabushi, dzumamoto) — snapshot refs before ApplyDamageToUnit
            _brushTargets.Clear();
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Team != team || u.Hp <= 0f || !GameData.GetUnit(u.Kind).HasClass(ArmorClass.Monk)) continue;
                _brushTargets.Add(u);
            }
            for (int i = 0; i < _brushTargets.Count; i++)
            {
                var u = _brushTargets[i];
                if (u.Hp <= 0f) continue;
                u.InvulnerableTimer = 0f;
                u.FireImmune = false;
                EmitEvent(SimEventType.HeroDragonFireball, team, u.X, u.Y + 0.6f, u.Z, u.Id);
                ApplyDamageToUnit(u, u.MaxHp + 99999f, DamageType.Spirit, team, 0.35f);
            }

            // 2. Purge clergy & non-Onijutsu heroes from queues
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team != team || b.Hp <= 0f || b.Queue.Count == 0) continue;
                for (int q = b.Queue.Count - 1; q >= 0; q--)
                {
                    if (b.Queue[q].Kind == ProductionKind.Unit)
                    {
                        var uk = (UnitKind)b.Queue[q].ItemId;
                        if (uk == UnitKind.Sohei || uk == UnitKind.UesugiYamabushi || uk == UnitKind.HeroDzumamoto || uk == UnitKind.HeroShiro)
                            b.Queue.RemoveAt(q);
                    }
                }
            }

            // 3. Ignite all Shrines so they burn to ashes
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team != team || b.Hp <= 0f || b.Kind != BuildingKind.Shrine || b.DemonBurning) continue;
                b.DemonBurning = true;
                EmitEvent(SimEventType.HeroDragonFireball, team, b.X, b.Y + 1.5f, b.Z, b.Id, "shrine_burn");
            }
            _covenantAlertedTeams.Add(team);
        }

        public void AdjustAlignment(int team, float delta, string reason = "")
        {
            if (!TeamConstants.IsPlayableTeam(team)) return;
            var player = Players[team];
            if (player.Defeated) return;

            float next = Math.Clamp(player.Alignment + delta, -500f, 500f);
            player.Alignment = next;
            float kitsuneScore = MathF.Max(0f, next);
            float oniScore = MathF.Max(0f, -next);
            Vec2 basePos = Map.HasPlayerBase[team] ? Map.PlayerBases[team] : Map.PlayerBase;

            void SpawnBonusUnits(UnitKind kind, int count, List<int> bucket)
            {
                for (int i = 0; i < count; i++)
                {
                    float ang = (i / (float)Math.Max(1, count)) * MathF.PI * 2f + _rng.NextFloat() * 0.5f;
                    float sx = Math.Clamp(basePos.X + MathF.Cos(ang) * 6.5f, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                    float sz = Math.Clamp(basePos.Z + MathF.Sin(ang) * 6.5f, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                    var sp = SpawnUnitEntity(team, kind, sx, sz, ang);
                    bucket.Add(sp.Id);
                }
                RecomputePopulation(team);
            }

            int PickEnemyTeam()
            {
                for (int i = 0; i < _activeTeams.Length; i++)
                    if (_activeTeams[i] != team && !Players[_activeTeams[i]].Defeated) return _activeTeams[i];
                return team == 0 ? 1 : 0;
            }

            void DefectUnits(List<int> bucket, UnitKind fallbackKind)
            {
                int enemy = PickEnemyTeam();
                Vec2 enemyBase = Map.HasPlayerBase[enemy] ? Map.PlayerBases[enemy] : Map.AiBase;
                for (int i = 0; i < bucket.Count; i++)
                {
                    if (_unitById.TryGetValue(bucket[i], out var existing) && existing.Hp > 0f)
                    {
                        existing.Team = enemy;
                        existing.Selected = false;
                        existing.Order = new UnitOrder { Kind = OrderKind.AttackMove, HasTargetPos = true, TargetPos = basePos };
                    }
                    else
                    {
                        float ang = i * 1.3f;
                        SpawnUnitEntity(enemy, fallbackKind, enemyBase.X + MathF.Cos(ang) * 5.5f, enemyBase.Z + MathF.Sin(ang) * 5.5f, ang);
                    }
                }
                bucket.Clear();
                RecomputePopulation(team);
                RecomputePopulation(enemy);
            }

            int[] tiers = { 100, 200, 300, 400, 500 };
            foreach (int tier in tiers)
            {
                bool hasK = player.KitsuneGrantedTiers.Contains(tier);
                if (kitsuneScore >= tier && !hasK)
                {
                    player.KitsuneGrantedTiers.Add(tier);
                    if (tier == 100) { player.Resources.Food += 250f; player.Resources.Wood += 200f; }
                    else if (tier == 300) SpawnBonusUnits(UnitKind.Sohei, 3, player.KitsuneBonusUnitIds);
                    else if (tier == 500) { player.Resources.Gold += 400f; SpawnBonusUnits(UnitKind.UesugiYamabushi, 2, player.KitsuneBonusUnitIds); }
                    EmitEvent(SimEventType.KarmaShift, team, basePos.X, Map.SampleHeight(basePos.X, basePos.Z) + 1.5f, basePos.Z, -1, $"kitsune_up:{tier}");
                }
                else if (kitsuneScore < tier && hasK)
                {
                    player.KitsuneGrantedTiers.Remove(tier);
                    if (tier == 100) { player.Resources.Food -= 250f; player.Resources.Wood -= 200f; }
                    else if (tier == 300) DefectUnits(player.KitsuneBonusUnitIds, UnitKind.Sohei);
                    else if (tier == 500) { player.Resources.Gold -= 400f; DefectUnits(player.KitsuneBonusUnitIds, UnitKind.UesugiYamabushi); }
                    EmitEvent(SimEventType.KarmaShift, team, basePos.X, Map.SampleHeight(basePos.X, basePos.Z) + 1.5f, basePos.Z, -1, $"kitsune_down:{tier}");
                }

                bool hasO = player.OniGrantedTiers.Contains(tier);
                if (oniScore >= tier && !hasO)
                {
                    player.OniGrantedTiers.Add(tier);
                    if (tier == 100) { player.Resources.Gold += 250f; player.Resources.Stone += 150f; }
                    else if (tier == 300) SpawnBonusUnits(UnitKind.Samurai, 3, player.OniBonusUnitIds);
                    else if (tier == 500) { player.Resources.Gold += 450f; SpawnBonusUnits(UnitKind.TakedaAkazonae, 2, player.OniBonusUnitIds); }
                    EmitEvent(SimEventType.KarmaShift, team, basePos.X, Map.SampleHeight(basePos.X, basePos.Z) + 1.5f, basePos.Z, -1, $"oni_up:{tier}");
                }
                else if (oniScore < tier && hasO)
                {
                    player.OniGrantedTiers.Remove(tier);
                    if (tier == 100) { player.Resources.Gold -= 250f; player.Resources.Stone -= 150f; }
                    else if (tier == 300) DefectUnits(player.OniBonusUnitIds, UnitKind.Samurai);
                    else if (tier == 500) { player.Resources.Gold -= 450f; DefectUnits(player.OniBonusUnitIds, UnitKind.TakedaAkazonae); }
                    EmitEvent(SimEventType.KarmaShift, team, basePos.X, Map.SampleHeight(basePos.X, basePos.Z) + 1.5f, basePos.Z, -1, $"oni_down:{tier}");
                }
            }
            if (!string.IsNullOrEmpty(reason) && MathF.Abs(delta) >= 15f)
                EmitEvent(SimEventType.KarmaShift, team, basePos.X, Map.SampleHeight(basePos.X, basePos.Z) + 1f, basePos.Z, -1, $"{(delta > 0 ? "kitsune_info" : "oni_info")}:{MathF.Round(MathF.Abs(next))}:{reason}");
        }

        public bool PrayAtAltar(int team, int buildingId)
        {
            if (!IsValidTeam(team)) return false;
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Team != team || b.Kind != BuildingKind.HeroAltar || !b.IsConstructed || b.Hp <= 0f)
                return false;
            var player = Players[team];
            if (player.Defeated || HasDemonBarracks(team) || player.AltarPrayerCooldown > 0.05f) return false;

            var cost = new Resources(0, 35, 45, 0);
            if (Config.Mode != GameMode.Training)
            {
                if (!player.Resources.CanAfford(cost)) return false;
                player.Resources.Deduct(cost);
            }
            player.AltarPrayerCooldown = 22.0f;

            bool nearMonk = false;
            _spatial.QueryRadius(b.X, b.Z, 8.5f, Units, _brushScratch);
            int uCount = Units.Count;
            for (int k = 0; k < _brushScratch.Count; k++)
            {
                int idx = _brushScratch[k];
                if ((uint)idx >= (uint)uCount) continue;
                var u = Units[idx];
                if (u.Team == team && (u.Kind == UnitKind.Sohei || u.Kind == UnitKind.UesugiYamabushi)) { nearMonk = true; break; }
            }
            float gain = nearMonk ? 30f : 24f;
            AdjustAlignment(team, gain, $"Молитва Богине Кицунэ (+{gain})");
            EmitEvent(SimEventType.HealPulse, team, b.X, b.Y + 1.8f, b.Z, b.Id);
            EmitEvent(SimEventType.AmaterasuBlessing, team, b.X, b.Y + 1.5f, b.Z, b.Id, $"altar_prayer|{gain}");
            return true;
        }

        // =========================================================================
        // CELESTIAL BRUSH POWERS (BLOOM, THUNDER, GALE)
        // =========================================================================

        public bool CastBrushPower(int team, BrushPowerId powerId, float x, float z)
        {
            if (Winner >= 0 || !TeamConstants.IsPlayableTeam(team)) return false;
            var player = Players[team];
            if (player.Defeated) return false;

            var power = GameData.GetBrush(powerId);
            if (player.BrushCooldowns[(int)powerId] > 0f) return false;

            bool isFree = Config.Mode == GameMode.Training && team == 0;
            float effCost = MathF.Round(power.SpiritCost * GameData.GetCiv(player.Civ).Modifiers.BrushCostMultiplier);
            if (!isFree && player.Spirit < effCost) return false;

            if (isFree) { player.Spirit = player.MaxSpirit; player.BrushCooldowns[(int)powerId] = 1.5f; }
            else { player.Spirit = MathF.Max(0f, player.Spirit - effCost); player.BrushCooldowns[(int)powerId] = power.Cooldown; }

            float cx = Math.Clamp(x, -MapData.MapHalf + 1f, MapData.MapHalf - 1f);
            float cz = Math.Clamp(z, -MapData.MapHalf + 1f, MapData.MapHalf - 1f);
            float cy = Map.SampleHeight(cx, cz);

            _spatial.QueryRadius(cx, cz, power.Radius, Units, _brushScratch);
            CopySpatialUnits(_brushScratch, _brushTargets);
            if (powerId == BrushPowerId.Bloom)
            {
                for (int k = 0; k < _brushTargets.Count; k++)
                {
                    var u = _brushTargets[k];
                    if (u.Team != team || u.Hp <= 0f) continue;
                    u.Hp = MathF.Min(u.MaxHp, u.Hp + 70f);
                    u.BuffTimer = MathF.Max(u.BuffTimer, 12f);
                }
                EmitEvent(SimEventType.BrushBloom, team, cx, cy, cz, -1, "bloom");
                return true;
            }

            if (powerId == BrushPowerId.Thunder)
            {
                for (int k = 0; k < _brushTargets.Count; k++)
                {
                    var u = _brushTargets[k];
                    if (AreTeamsHostile(team, u.Team) && u.Hp > 0f)
                        ApplyDamageToUnit(u, 50f, DamageType.Spirit, team, 0.24f);
                }
                for (int i = 0; i < Buildings.Count; i++)
                {
                    var b = Buildings[i];
                    if (AreTeamsHostile(team, b.Team) && b.Hp > 0f && Hypot(b.X - cx, b.Z - cz) <= power.Radius + b.Radius * 0.5f)
                        ApplyDamageToBuilding(b, 65f, DamageType.Spirit, team);
                }
                EmitEvent(SimEventType.BrushThunder, team, cx, cy, cz, -1, "thunder");
                return true;
            }

            if (powerId == BrushPowerId.Sunrise)
            {
                SolarReveals.Add(new SolarRevealBeacon
                {
                    Id = _nextId++,
                    Team = team,
                    X = cx,
                    Z = cz,
                    Radius = 20f,
                    TimeRemaining = 14f,
                });
                Fog.Update(0f, Units, Buildings, true, SolarReveals);

                for (int k = 0; k < _brushTargets.Count; k++)
                {
                    var u = _brushTargets[k];
                    if (u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                    if (u.Team == team)
                    {
                        u.Hp = MathF.Min(u.MaxHp, u.Hp + 35f);
                        u.SolarBuffTimer = MathF.Max(u.SolarBuffTimer, 10f);
                        u.BuffTimer = MathF.Max(u.BuffTimer, 10f);
                    }
                    else if (AreTeamsHostile(team, u.Team))
                    {
                        if (u.StealthTimer > 0f) u.StealthTimer = 0f;
                        bool isShinobi = u.Kind == UnitKind.Shinobi || u.Kind == UnitKind.IgaJonin;
                        if (isShinobi || IsDemonUnit(u))
                            ApplyDamageToUnit(u, 45f, DamageType.Spirit, team, 0.25f);
                    }
                }

                for (int i = 0; i < Animals.Count; i++)
                {
                    var a = Animals[i];
                    if (a.Dead || !a.IsMythic || !a.IsHostile) continue;
                    if (Hypot(a.X - cx, a.Z - cz) <= power.Radius)
                        ApplyDamageToAnimal(a, 45f, null);
                }

                EmitEvent(SimEventType.BrushSunrise, team, cx, cy, cz, -1, "sunrise");
                return true;
            }

            // Gale
            for (int k = 0; k < _brushTargets.Count; k++)
            {
                var u = _brushTargets[k];
                if (u.Hp <= 0f) continue;
                if (u.Team == team)
                {
                    u.BuffTimer = MathF.Max(u.BuffTimer, 12f);
                }
                else if (AreTeamsHostile(team, u.Team))
                {
                    ApplyKnockback(u, cx, cz, 5.5f);
                    ApplyDamageToUnit(u, 25f, DamageType.Spirit, team, 0.22f);
                }
            }
            EmitEvent(SimEventType.BrushGale, team, cx, cy, cz, -1, "gale");
            return true;
        }

        // =========================================================================
        // ALTAR HEROES (LEVEL 1-10 + ALL 12 SKILLS)
        // =========================================================================

        public bool HasActiveOrQueuedAltarHero(int team)
        {
            for (int i = 0; i < Units.Count; i++)
                if (Units[i].Team == team && Units[i].Hp > 0f && GameData.GetUnit(Units[i].Kind).IsAltarHero) return true;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team != team || b.Hp <= 0f) continue;
                for (int q = 0; q < b.Queue.Count; q++)
                    if (b.Queue[q].Kind == ProductionKind.Unit && GameData.GetUnit((UnitKind)b.Queue[q].ItemId).IsAltarHero) return true;
            }
            return false;
        }

        private void ApplyHeroLevelStats(UnitEntity u, int level, bool refillVitals)
        {
            level = Math.Clamp(level, 1, 10);
            u.HeroLevel = level;
            u.HeroXpNext = 120f + (level - 1) * 90f;
            u.HeroAttrFire = 14 + (level - 1) * 3;
            u.HeroAttrSteel = 12 + (level - 1) * 2;
            u.HeroAttrSpirit = 12 + (level - 1) * 3;
            float baseMaxHp = ComputeUnitMaxHp(u.Team, u.Kind) + (level - 1) * 55f;
            float baseMaxMana = 160f + (level - 1) * 28f;
            float hpDelta = baseMaxHp - u.MaxHp;
            u.MaxHp = baseMaxHp;
            u.HeroMaxMana = baseMaxMana;
            if (refillVitals) { u.Hp = u.MaxHp; u.HeroMana = u.HeroMaxMana; }
            else { u.Hp = MathF.Min(u.MaxHp, u.Hp + MathF.Max(0f, hpDelta)); u.HeroMana = MathF.Min(u.HeroMaxMana, u.HeroMana + 28f); }
        }

        private void GrantHeroXpNear(int team, float x, float z, float xp)
        {
            for (int i = 0; i < Units.Count; i++)
            {
                var h = Units[i];
                if (h.Team != team || h.Hp <= 0f || !GameData.GetUnit(h.Kind).IsAltarHero || h.HeroLevel >= 10) continue;
                if (Hypot(h.X - x, h.Z - z) <= 28f)
                {
                    h.HeroXp += xp;
                    while (h.HeroXp >= h.HeroXpNext && h.HeroLevel < 10)
                    {
                        h.HeroXp -= h.HeroXpNext;
                        ApplyHeroLevelStats(h, h.HeroLevel + 1, false);
                        EmitEvent(SimEventType.HeroLevelUp, team, h.X, h.Y + 1.8f, h.Z, h.Id, h.HeroLevel.ToString());
                    }
                }
            }
        }

        private float GetHeroCooldownMultiplier(int team)
        {
            if (!IsValidTeam(team)) return 1f;
            float mult = 1f;
            foreach (var tid in Players[team].ResearchedTechs)
                mult *= GameData.GetTech(tid).Effects.HeroCooldownMultiplier;
            return mult;
        }

        public bool CastHeroSkill(int team, int heroUnitId, int slot, float targetX, float targetZ, int targetUnitId = -1)
        {
            if (slot < 0 || slot > 3) return false;
            if (!_unitById.TryGetValue(heroUnitId, out var hero) || hero.Team != team || hero.Hp <= 0f ||
                hero.GarrisonedInId >= 0 || !GameData.GetUnit(hero.Kind).IsAltarHero)
                return false;
            if (hero.StunTimer > 0f || hero.GrappledByAnimalId >= 0) return false;

            var skills = GameData.GetHeroSkills(hero.Kind);
            var meta = skills[slot];
            if (hero.HeroSkillCooldowns[slot] > 0.05f || hero.HeroMana < meta.ManaCost) return false;

            int lvl = Math.Max(1, hero.HeroLevel);
            float cdMult = GetHeroCooldownMultiplier(team);

            // ---------------- HERO: DZUMAMOTO ----------------
            if (hero.Kind == UnitKind.HeroDzumamoto)
            {
                if (slot == 0) // Orbs of Harmony
                {
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[0] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.HeroCastAnimState = UnitAnimState.CastSlam;
                    hero.HeroCastAnimTimer = 0.78f;
                    float instantHeal = 22f + lvl * 3f;
                    _spatial.QueryRadius(hero.X, hero.Z, 14.5f, Units, _brushScratch);
                    CopySpatialUnits(_brushScratch, _brushTargets);
                    for (int k = 0; k < _brushTargets.Count; k++)
                    {
                        var ally = _brushTargets[k];
                        if (ally.Team != team || ally.Hp <= 0f) continue;
                        ally.Hp = MathF.Min(ally.MaxHp, ally.Hp + instantHeal);
                        ally.RegenOrbTimer = MathF.Max(ally.RegenOrbTimer, 10f);
                        ally.RegenOrbTickTimer = 0.5f;
                    }
                    EmitEvent(SimEventType.HeroSolarOrbs, team, hero.X, hero.Y + 1.4f, hero.Z, hero.Id);
                    return true;
                }
                if (slot == 1) // Solar Transcendence (5s full invulnerability dome)
                {
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[1] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.HeroCastAnimState = UnitAnimState.CastSummon;
                    hero.HeroCastAnimTimer = 1.15f;
                    hero.TranscendenceTimer = 5.0f;
                    hero.InvulnerableTimer = MathF.Max(hero.InvulnerableTimer, 5.0f);
                    _spatial.QueryRadius(hero.X, hero.Z, 11.5f, Units, _brushScratch);
                    CopySpatialUnits(_brushScratch, _brushTargets);
                    for (int k = 0; k < _brushTargets.Count; k++)
                    {
                        var ally = _brushTargets[k];
                        if (ally.Team == team && ally.Hp > 0f)
                            ally.InvulnerableTimer = MathF.Max(ally.InvulnerableTimer, 5.0f);
                    }
                    EmitEvent(SimEventType.HeroSolarAegis, team, hero.X, hero.Y + 1.2f, hero.Z, hero.Id);
                    return true;
                }
                if (slot == 2) // Eclipse Curse
                {
                    float cx = Math.Clamp(targetX, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float cz = Math.Clamp(targetZ, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    hero.Rotation = MathF.Atan2(cx - hero.X, cz - hero.Z);
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[2] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.HeroCastAnimState = UnitAnimState.CastSlam;
                    hero.HeroCastAnimTimer = 0.78f;
                    _spatial.QueryRadius(cx, cz, 9.5f, Units, _brushScratch);
                    CopySpatialUnits(_brushScratch, _brushTargets);
                    for (int k = 0; k < _brushTargets.Count; k++)
                    {
                        var enemy = _brushTargets[k];
                        if (!AreTeamsHostile(team, enemy.Team) || enemy.Hp <= 0f || enemy.InvulnerableTimer > 0f) continue;
                        enemy.CurseTimer = MathF.Max(enemy.CurseTimer, 8.0f);
                        enemy.SlowTimer = MathF.Max(enemy.SlowTimer, 8.0f);
                    }
                    EmitEvent(SimEventType.HeroEclipseCurse, team, cx, Map.SampleHeight(cx, cz) + 0.6f, cz, hero.Id);
                    return true;
                }
                // Slot 3: Summon the Sun
                hero.HeroMana -= meta.ManaCost;
                hero.HeroSkillCooldowns[3] = meta.Cooldown * cdMult;
                CancelPendingAttack(hero);
                hero.HeroCastAnimState = UnitAnimState.CastDevour;
                hero.HeroCastAnimTimer = 1.65f;
                SolarSuns.Add(new SolarSunEntity
                {
                    Id = _nextId++, Team = team, CasterUnitId = hero.Id,
                    X = hero.X, Y = hero.Y + 5.2f, Z = hero.Z, Age = 0f, MaxLife = 4.8f, Detonated = false
                });
                EmitEvent(SimEventType.HeroSolarZenithStart, team, hero.X, hero.Y + 5.2f, hero.Z, hero.Id);
                return true;
            }

            // ---------------- HERO: SHIRO & DRAGON KANSAI ----------------
            if (hero.Kind == UnitKind.HeroShiro)
            {
                bool isSeparated = hero.ShiroDismountedTimer > 0.05f;
                if (slot == 0) // Celestial Flight
                {
                    if (isSeparated) return false;
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[0] = meta.Cooldown * cdMult;
                    hero.FlyingTimer = 6.5f;
                    hero.HeroCastAnimState = UnitAnimState.CastSummon;
                    hero.HeroCastAnimTimer = 0.45f;
                    if (hero.Waypoints.Count > 0)
                    {
                        var dest = hero.Waypoints[hero.Waypoints.Count - 1];
                        hero.Waypoints.Clear();
                        hero.Waypoints.Add(dest);
                    }
                    EmitEvent(SimEventType.HeroDragonFlight, team, hero.X, hero.Y + 1.2f, hero.Z, hero.Id);
                    return true;
                }
                if (slot == 1) // Kansai Fireball
                {
                    float tx = Math.Clamp(targetX, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float tz = Math.Clamp(targetZ, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float dx = tx - hero.X, dz = tz - hero.Z;
                    float dist = Hypot(dx, dz);
                    if (dist > 17f && dist > 0.01f) { tx = hero.X + (dx / dist) * 17f; tz = hero.Z + (dz / dist) * 17f; }
                    hero.Rotation = MathF.Atan2(tx - hero.X, tz - hero.Z);
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[1] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.HeroCastAnimState = UnitAnimState.CastSlam;
                    hero.HeroCastAnimTimer = 0.72f;
                    float mouthY = hero.Y + (IsUnitFlying(hero) ? 3.5f : 2.15f);
                    SpawnProjectile(ProjectileKind.DragonFireball, team, 68f + lvl * 8f, DamageType.Spirit, 24f, 3.5f,
                        new Vec3(hero.X + MathF.Sin(hero.Rotation) * 1.9f, mouthY, hero.Z + MathF.Cos(hero.Rotation) * 1.9f),
                        new Vec3(tx, Map.SampleHeight(tx, tz) + 0.5f, tz), -1, PendingTargetType.Ground, 18.5f, 1.4f,
                        isFlaming: true, effectBurn: 4.5f, knockback: 2.2f, sourceUnitId: hero.Id);
                    EmitEvent(SimEventType.HeroDragonFireball, team, hero.X, mouthY, hero.Z, hero.Id);
                    return true;
                }
                if (slot == 2) // Hail of Arrows (5 + 1 per nearby allied archer up to 15)
                {
                    float tx = Math.Clamp(targetX, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float tz = Math.Clamp(targetZ, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    hero.Rotation = MathF.Atan2(tx - hero.X, tz - hero.Z);
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[2] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.AnimState = UnitAnimState.Attack;
                    hero.AttackCooldown = MathF.Max(hero.AttackCooldown, 0.72f);

                    int nearbyArchers = 0;
                    _spatial.QueryRadius(hero.X, hero.Z, 15.0f, Units, _brushScratch);
                    CopySpatialUnits(_brushScratch, _brushTargets);
                    for (int k = 0; k < _brushTargets.Count && nearbyArchers < 10; k++)
                    {
                        var ally = _brushTargets[k];
                        if (ally.Team == team && ally.Hp > 0f && ally.Id != hero.Id && (ally.Kind == UnitKind.Yumi || ally.Kind == UnitKind.OdaTanegashima || ally.Kind == UnitKind.Teppo))
                        {
                            ally.Rotation = MathF.Atan2(tx - ally.X, tz - ally.Z);
                            ally.AnimState = UnitAnimState.Attack;
                            nearbyArchers++;
                        }
                    }
                    int totalArrows = Math.Min(15, 5 + nearbyArchers);
                    float totalSplash = totalArrows * (12f + MathF.Floor((lvl - 1) * 1.2f));
                    if (SunmoPeaceTimer <= 0f)
                    {
                        _spatial.QueryRadius(tx, tz, 5.2f, Units, _brushScratch);
                        CopySpatialUnits(_brushScratch, _brushTargets);
                        for (int k = 0; k < _brushTargets.Count; k++)
                        {
                            var e = _brushTargets[k];
                            if (!AreTeamsHostile(team, e.Team) || e.Hp <= 0f) continue;
                            float d = Hypot(e.X - tx, e.Z - tz);
                            if (d <= 4.4f + e.Radius)
                            {
                                float falloff = 1f - (d / (4.4f + e.Radius)) * 0.35f;
                                ApplyDamageToUnit(e, MathF.Max(12f, MathF.Round(totalSplash * falloff)), DamageType.Pierce, team, 0.22f, false, hero.Id);
                            }
                        }
                        for (int b = 0; b < Buildings.Count; b++)
                        {
                            var bl = Buildings[b];
                            if (AreTeamsHostile(team, bl.Team) && bl.Hp > 0f && Hypot(bl.X - tx, bl.Z - tz) <= 4.4f + bl.Radius)
                                ApplyDamageToBuilding(bl, MathF.Round(totalSplash * 0.45f), DamageType.Pierce, team);
                        }
                    }
                    EmitEvent(SimEventType.HeroArrowHail, team, tx, Map.SampleHeight(tx, tz) + 0.35f, tz, hero.Id, totalArrows.ToString());
                    return true;
                }
                // Slot 3: Dragon Separation (spawns controllable Kansai Dragon for 12s)
                if (isSeparated) return false;
                hero.HeroMana -= meta.ManaCost;
                hero.HeroSkillCooldowns[3] = meta.Cooldown * cdMult;
                CancelPendingAttack(hero);
                hero.FlyingTimer = 0f;
                hero.ShiroDismountedTimer = 12.0f;
                hero.HeroCastAnimState = UnitAnimState.CastSummon;
                hero.HeroCastAnimTimer = 0.55f;

                float dxS = Math.Clamp(hero.X + MathF.Sin(hero.Rotation) * 2.2f, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                float dzS = Math.Clamp(hero.Z + MathF.Cos(hero.Rotation) * 2.2f, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                var dragon = SpawnUnitEntity(team, UnitKind.KansaiDragon, dxS, dzS, hero.Rotation);
                dragon.SummonTimer = 12.0f;
                dragon.SummonMaxTimer = 12.0f;
                dragon.FlyingTimer = 12.5f;
                dragon.DragonOwnerHeroId = hero.Id;
                dragon.FireImmune = true;
                dragon.AnimState = UnitAnimState.Fly;
                dragon.MaxHp = 340f + (lvl - 1) * 28f;
                dragon.Hp = dragon.MaxHp;
                var nearE = FindNearestHostileUnit(dragon.X, dragon.Z, team, 34f, 0f, true, allowNeutralShumon: false, prioritizeCombat: true);
                if (nearE != null)
                {
                    dragon.Order = new UnitOrder { Kind = OrderKind.AttackMove, HasTargetPos = true, TargetPos = new Vec2(nearE.X, nearE.Z) };
                    dragon.Waypoints.Add(new Vec2(nearE.X, nearE.Z));
                }
                EmitEvent(SimEventType.HeroDragonSplit, team, hero.X, hero.Y + 1.4f, hero.Z, dragon.Id);
                return true;
            }

            // ---------------- HERO: DEMON ONIJUTSU ----------------
            if (slot == 0) // Lava Fissure
            {
                float dirX = MathF.Sin(hero.Rotation), dirZ = MathF.Cos(hero.Rotation);
                float dx = targetX - hero.X, dz = targetZ - hero.Z;
                float len = Hypot(dx, dz);
                if (len > 0.4f) { dirX = dx / len; dirZ = dz / len; }
                hero.Rotation = MathF.Atan2(dirX, dirZ);
                hero.HeroMana -= meta.ManaCost;
                hero.HeroSkillCooldowns[0] = meta.Cooldown * cdMult;
                CancelPendingAttack(hero);
                hero.HeroCastAnimState = UnitAnimState.CastSlam;
                hero.HeroCastAnimTimer = 0.85f;
                float sx = Math.Clamp(hero.X + dirX * 1.15f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                float sz = Math.Clamp(hero.Z + dirZ * 1.15f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                float ex = Math.Clamp(sx + dirX * 12.5f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                float ez = Math.Clamp(sz + dirZ * 12.5f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                LavaFissures.Add(new LavaFissureEntity
                {
                    Id = _nextId++, Team = team, SourceUnitId = hero.Id,
                    StartX = sx, StartZ = sz, EndX = ex, EndZ = ez, Width = 2.55f,
                    Life = 5.5f, MaxLife = 5.5f, Dps = 28f + lvl * 4f, TickTimer = 0.05f
                });
                EmitEvent(SimEventType.HeroLavaFissure, team, (sx + ex) * 0.5f, Map.SampleHeight((sx + ex) * 0.5f, (sz + ez) * 0.5f), (sz + ez) * 0.5f, hero.Id);
                return true;
            }
            if (slot == 1) // Terracotta Horde (10 emerging statues; global max 1 army on entire map)
            {
                bool terracottaExists = false;
                for (int i = 0; i < Units.Count; i++)
                {
                    var cu = Units[i];
                    if (cu.Hp <= 0f) continue;
                    if (cu.Kind == UnitKind.TerracottaWarrior || cu.PendingSummonTimer > 0f)
                    {
                        terracottaExists = true;
                        break;
                    }
                }
                if (terracottaExists)
                {
                    const string limitMsg = "На карте уже призвана Терракотовая армия (макс. 1 на всю карту)!";
                    _activeDialog = new QuestDialogPrompt
                    {
                        Id = _nextDialogId++,
                        Speaker = "Демон Онидзюцу · 陶軍",
                        Title = "Орда Терракоты",
                        Text = limitMsg,
                        QuestKind = "terracotta_limit",
                    };
                    _dialogClearTimer = 4.5f;
                    EmitEvent(SimEventType.ToastNotice, team, hero.X, hero.Y + 1.2f, hero.Z, hero.Id, limitMsg);
                    return false;
                }

                hero.HeroMana -= meta.ManaCost;
                hero.HeroSkillCooldowns[1] = meta.Cooldown * cdMult;
                CancelPendingAttack(hero);
                hero.HeroCastAnimState = UnitAnimState.CastSummon;
                hero.HeroCastAnimTimer = 1.05f;
                hero.PendingSummonTimer = 0.36f;
                return true;
            }
            if (slot == 3) // Demonic Legion (10 resurrected red horned fire copies)
            {
                hero.HeroMana -= meta.ManaCost;
                hero.HeroSkillCooldowns[3] = meta.Cooldown * cdMult;
                CancelPendingAttack(hero);
                hero.HeroCastAnimState = UnitAnimState.CastSummon;
                hero.HeroCastAnimTimer = 1.05f;
                UnitKind[] fallback = { UnitKind.Samurai, UnitKind.Ashigaru, UnitKind.Cavalry, UnitKind.Yumi, UnitKind.Shinobi, UnitKind.Sohei, UnitKind.Teppo };

                for (int i = 0; i < 10; i++)
                {
                    UnitKind kind = _fallenUnits.Count > 0 ? _fallenUnits[_rng.NextInt(_fallenUnits.Count)].kind : fallback[_rng.NextInt(fallback.Length)];
                    int ring = i < 5 ? 0 : 1;
                    float ang = hero.Rotation - MathF.PI * 0.72f + ((i % 5) / 4f) * MathF.PI * 1.44f + ring * 0.22f;
                    float rad = ring == 0 ? 2.4f : 3.8f;
                    float sx = Math.Clamp(hero.X + MathF.Sin(ang) * rad, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                    float sz = Math.Clamp(hero.Z + MathF.Cos(ang) * rad, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                    var clone = SpawnUnitEntity(team, kind, sx, sz, hero.Rotation);
                    clone.IsDemonCopy = true;
                    clone.FireImmune = true;
                    clone.DemonFireAuraTick = 0.4f + (i % 5) * 0.1f;
                    clone.SummonTimer = 32f; clone.SummonMaxTimer = 32f;
                    float rise = 1.12f + (i % 5) * 0.08f;
                    clone.EmergeTimer = rise; clone.EmergeMaxTimer = rise;
                    clone.AnimState = UnitAnimState.Emerge;
                    clone.MaxHp = MathF.Round(clone.MaxHp * 1.15f + (lvl - 1) * 8f);
                    clone.Hp = clone.MaxHp;
                }
                EmitEvent(SimEventType.HeroDemonLegion, team, hero.X, hero.Y + 0.8f, hero.Z, hero.Id);
                return true;
            }

            // Slot 2: Devour
            UnitEntity? victim = null;
            bool IsEdible(UnitEntity u) => u.Hp > 0f && u.GarrisonedInId < 0 && u.Id != hero.Id &&
                u.Kind != UnitKind.Daimyo && u.Kind != UnitKind.KansaiDragon && !GameData.GetUnit(u.Kind).IsAltarHero;

            if (targetUnitId >= 0 && _unitById.TryGetValue(targetUnitId, out var hovered) && AreTeamsHostile(team, hovered.Team) && IsEdible(hovered))
                victim = hovered;
            if (victim == null)
            {
                _spatial.QueryRadius(hero.X, hero.Z, 15.5f, Units, _brushScratch);
                float bestD = 15.5f;
                int uCount = Units.Count;
                for (int k = 0; k < _brushScratch.Count; k++)
                {
                    int idx = _brushScratch[k];
                    if ((uint)idx >= (uint)uCount) continue;
                    var cand = Units[idx];
                    if (!AreTeamsHostile(team, cand.Team) || !IsEdible(cand) || cand.StealthTimer > 0f) continue;
                    float d = Hypot(cand.X - hero.X, cand.Z - hero.Z);
                    if (d < bestD) { bestD = d; victim = cand; }
                }
            }
            if (victim == null) return false;

            if (Hypot(victim.X - hero.X, victim.Z - hero.Z) <= 4.35f + victim.Radius)
            {
                ExecuteHeroDevour(hero, victim);
            }
            else
            {
                hero.DevourTargetUnitId = victim.Id;
                hero.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = victim.Id, HasTargetPos = true, TargetPos = new Vec2(victim.X, victim.Z) };
                AssignUnitPath(hero, victim.X, victim.Z, true);
            }
            return true;
        }

        private void SpawnTerracottaHorde(UnitEntity hero)
        {
            for (int i = 0; i < 10; i++)
            {
                int ring = i < 5 ? 0 : 1;
                float ang = hero.Rotation - MathF.PI * 0.65f + ((i % 5) / 4f) * MathF.PI * 1.3f + ring * 0.25f;
                float rad = ring == 0 ? 2.5f : 4.0f;
                float sx = Math.Clamp(hero.X + MathF.Sin(ang) * rad, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                float sz = Math.Clamp(hero.Z + MathF.Cos(ang) * rad, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                var stat = SpawnUnitEntity(hero.Team, UnitKind.TerracottaWarrior, sx, sz, hero.Rotation);
                stat.SummonTimer = 32f; stat.SummonMaxTimer = 32f;
                stat.EmergeTimer = 0.85f; stat.EmergeMaxTimer = 0.85f;
                stat.AwakenDelay = 0.15f + i * 0.14f;
                stat.AnimState = UnitAnimState.Emerge;
            }
            EmitEvent(SimEventType.HeroTerracottaHorde, hero.Team, hero.X, hero.Y + 0.5f, hero.Z, hero.Id);
        }

        private void ExecuteHeroDevour(UnitEntity hero, UnitEntity victim)
        {
            var meta = GameData.HeroOnijutsuSkills[2];
            if (hero.HeroSkillCooldowns[2] > 0.05f || victim.DevouredByHeroId >= 0 || victim.Hp <= 0f)
            {
                hero.DevourTargetUnitId = -1;
                return;
            }
            hero.HeroSkillCooldowns[2] = meta.Cooldown * GetHeroCooldownMultiplier(hero.Team);
            hero.DevourTargetUnitId = -1;
            CancelPendingAttack(hero); CancelPendingAttack(victim);
            hero.Rotation = MathF.Atan2(victim.X - hero.X, victim.Z - hero.Z);
            hero.HeroCastAnimState = UnitAnimState.CastDevour;
            hero.HeroCastAnimTimer = 1.28f;
            hero.DevourVictimId = victim.Id;
            hero.DevourProgress = 0f;
            hero.DevourChomped = false;

            bool isCav = victim.Kind == UnitKind.Cavalry || victim.Kind == UnitKind.TakedaAkazonae;
            victim.DevouredByHeroId = hero.Id;
            victim.DevourDismounted = isCav;
            victim.Order = new UnitOrder { Kind = OrderKind.Idle };
            victim.Waypoints.Clear();
            victim.Selected = false;
            EmitEvent(SimEventType.HeroDevourGrab, hero.Team, victim.X, victim.Y + 0.9f, victim.Z, victim.Id, isCav ? "cavalry" : "infantry");
        }

        private void UpdateLavaFissures(float dt)
        {
            for (int i = LavaFissures.Count - 1; i >= 0; i--)
            {
                var f = LavaFissures[i];
                f.Life -= dt;
                if (f.Life <= 0f) { LavaFissures.RemoveAt(i); continue; }
                f.TickTimer -= dt;
                if (f.TickTimer > 0f) continue;
                f.TickTimer = 0.35f;

                float abx = f.EndX - f.StartX, abz = f.EndZ - f.StartZ;
                float abLenSq = MathF.Max(0.001f, abx * abx + abz * abz);
                float halfW = f.Width * 0.5f;
                float tickDmg = MathF.Max(4f, MathF.Round(f.Dps * 0.35f));

                float midX = (f.StartX + f.EndX) * 0.5f, midZ = (f.StartZ + f.EndZ) * 0.5f;
                _spatial.QueryRadius(midX, midZ, MathF.Sqrt(abLenSq) * 0.5f + halfW + 2f, Units, _fissureScratch);
                CopySpatialUnits(_fissureScratch, _fissureTargets);
                for (int k = 0; k < _fissureTargets.Count; k++)
                {
                    var u = _fissureTargets[k];
                    if (!AreTeamsHostile(f.Team, u.Team) || u.Hp <= 0f || u.FireImmune || u.IsDemonCopy || u.InvulnerableTimer > 0f) continue;
                    float t = Math.Clamp(((u.X - f.StartX) * abx + (u.Z - f.StartZ) * abz) / abLenSq, 0f, 1f);
                    float cx = f.StartX + abx * t, cz = f.StartZ + abz * t;
                    if (Hypot(u.X - cx, u.Z - cz) <= halfW + u.Radius)
                    {
                        ApplyDamageToUnit(u, tickDmg, DamageType.Spirit, f.Team, 0.24f, true, f.SourceUnitId);
                        if (u.Hp > 0f) IgniteUnit(u, 4.0f);
                    }
                }
            }
        }

        private void UpdateSolarSuns(float dt)
        {
            for (int i = SolarSuns.Count - 1; i >= 0; i--)
            {
                var s = SolarSuns[i];
                s.Age += dt;
                if (_unitById.TryGetValue(s.CasterUnitId, out var caster) && caster.Hp > 0f && caster.GarrisonedInId < 0)
                {
                    s.X = caster.X; s.Y = caster.Y + 5.2f; s.Z = caster.Z;
                }
                if (!s.Detonated && s.Age >= 1.35f)
                {
                    s.Detonated = true;
                    _spatial.QueryRadius(s.X, s.Z, 28f, Units, _sunScratch);
                    _sunTargets.Clear();
                    int uCount = Units.Count;
                    for (int k = 0; k < _sunScratch.Count; k++)
                    {
                        int idx = _sunScratch[k];
                        if ((uint)idx >= (uint)uCount) continue;
                        var u = Units[idx];
                        if (!AreTeamsHostile(s.Team, u.Team) || u.Hp <= 0f || u.Kind == UnitKind.Daimyo ||
                            GameData.GetUnit(u.Kind).IsAltarHero || u.InvulnerableTimer > 0f) continue;
                        _sunTargets.Add(u);
                    }
                    // Fisher-Yates shuffle & incinerate up to 10 enemies
                    for (int k = _sunTargets.Count - 1; k > 0; k--)
                    {
                        int r = _rng.NextInt(k + 1);
                        (_sunTargets[k], _sunTargets[r]) = (_sunTargets[r], _sunTargets[k]);
                    }
                    int strikeCount = Math.Min(10, _sunTargets.Count);
                    for (int k = 0; k < strikeCount; k++)
                    {
                        var v = _sunTargets[k];
                        if (v.Hp <= 0f) continue;
                        ApplyDamageToUnit(v, v.MaxHp + 9999f, DamageType.Spirit, s.Team, 0.42f, false, s.CasterUnitId);
                        EmitEvent(SimEventType.HeroSolarZenithStrike, s.Team, v.X, v.Y + 0.8f, v.Z, v.Id);
                    }
                    // +40% attack & speed buff to nearby allies for 8s
                    _spatial.QueryRadius(s.X, s.Z, 18f, Units, _sunScratch);
                    CopySpatialUnits(_sunScratch, _sunTargets);
                    for (int k = 0; k < _sunTargets.Count; k++)
                    {
                        var ally = _sunTargets[k];
                        if (ally.Team == s.Team && ally.Hp > 0f) ally.SolarBuffTimer = MathF.Max(ally.SolarBuffTimer, 8.0f);
                    }
                    if (strikeCount == 0) EmitEvent(SimEventType.HeroSolarZenithStrike, s.Team, s.X, s.Y - 3.5f, s.Z, s.CasterUnitId);
                }
                if (s.Age >= s.MaxLife) SolarSuns.RemoveAt(i);
            }
        }

        // =========================================================================
        // STEALTH, SUNMO GIFT, TOWN GUARDS & NEUTRAL QUESTS
        // =========================================================================

        public int ActivateShinobiStealth(int team, IReadOnlyList<int> unitIds)
        {
            int count = 0;
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Team != team || u.Hp <= 0f) continue;
                if (u.Kind != UnitKind.Shinobi && u.Kind != UnitKind.IgaJonin) continue;
                if (u.StealthCooldown > 0.05f) continue;
                u.StealthTimer = u.Kind == UnitKind.IgaJonin ? 12f : 10f;
                u.StealthCooldown = 28f;
                EmitEvent(SimEventType.ShinobiStealth, team, u.X, u.Y + 0.8f, u.Z, u.Id);
                count++;
            }
            return count;
        }

        public bool CastSunmoGift(int team)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return false;
            var p = Players[team];
            if ((!p.SunmoGiftUnlocked && Config.Mode != GameMode.Training) || p.SunmoGiftCooldown > 0.05f || SunmoPeaceTimer > 0.05f)
                return false;
            SunmoPeaceTimer = 30.0f;
            SunmoPeaceCasterTeam = team;
            p.SunmoGiftCooldown = 180.0f;
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Hp <= 0f) continue;
                if (u.Order.Kind == OrderKind.AttackUnit || u.Order.Kind == OrderKind.AttackBuilding)
                {
                    CancelPendingAttack(u);
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                    u.Waypoints.Clear();
                }
            }
            Vec2 bp = Map.HasPlayerBase[team] ? Map.PlayerBases[team] : Map.PlayerBase;
            _activeDialog = new QuestDialogPrompt
            {
                Id = _nextDialogId++,
                Speaker = "Богиня Суньмо · 孫母",
                Title = "Дар Суньмо активирован (30 сек)",
                Text = "Над всей долиной Синсю разлился священный свет Суньмо! На 30 секунд прекращены все сражения.",
                QuestKind = "sunmo",
            };
            _dialogClearTimer = 9.0f;
            EmitEvent(SimEventType.SunmoGift, team, bp.X, Map.SampleHeight(bp.X, bp.Z) + 2f, bp.Z, -1, "30");
            return true;
        }

        public int CallTownGuards(int team, int buildingId = -1)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return 0;
            var p = Players[team];
            if (p.Defeated || p.TownGuardCooldown > 0.05f) return 0;
            BuildingEntity? tc = null;
            if (buildingId >= 0 && _buildingById.TryGetValue(buildingId, out var b) && b.Team == team && b.Kind == BuildingKind.TownCenter && b.IsConstructed)
                tc = b;
            if (tc == null)
            {
                for (int i = 0; i < Buildings.Count; i++)
                    if (Buildings[i].Team == team && Buildings[i].Kind == BuildingKind.TownCenter && Buildings[i].IsConstructed && Buildings[i].Hp > 0f)
                    { tc = Buildings[i]; break; }
            }
            if (tc == null) return 0;

            UnitKind melee = p.Age >= 3 ? UnitKind.Samurai : UnitKind.Ashigaru;
            UnitKind[] guards = { melee, melee, melee, melee, UnitKind.Yumi, UnitKind.Yumi };
            for (int i = 0; i < guards.Length; i++)
            {
                float ang = (i / (float)guards.Length) * MathF.PI * 2f;
                float sx = Math.Clamp(tc.X + MathF.Cos(ang) * (tc.Radius + 2.2f), -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                float sz = Math.Clamp(tc.Z + MathF.Sin(ang) * (tc.Radius + 2.2f), -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                var g = SpawnUnitEntity(team, guards[i], sx, sz, ang);
                g.IsTownGuard = true; g.SummonTimer = 60f; g.SummonMaxTimer = 60f; g.BuffTimer = 60f;
            }
            p.TownGuardCooldown = 300f;
            EmitEvent(SimEventType.WarCry, team, tc.X, tc.Y + 1.4f, tc.Z, tc.Id, "town_guards");
            return guards.Length;
        }

        private void SpawnQuestSettlements()
        {
            var qz = Map.QuestZones;
            _samuraiQuest.HousePos = qz.SamuraiHouse;
            _samuraiQuest.CampPos = qz.BanditCamp;
            _edoiaQuest.EdoiaCenter = qz.EdoiaCity;
            _edoiaQuest.ShumonCenter = qz.ShumonVillage;

            // Samurai Homestead & Bandit Camp
            SpawnBuildingEntity(TeamConstants.NeutralQuest, BuildingKind.House, qz.SamuraiHouse.X, qz.SamuraiHouse.Z, 0f, true);
            var sam = SpawnUnitEntity(TeamConstants.NeutralQuest, UnitKind.QuestSamurai, qz.SamuraiHouse.X + 3.2f, qz.SamuraiHouse.Z + 1.5f, 0f);
            _samuraiQuest.SamuraiUnitId = sam.Id;
            var wife = SpawnUnitEntity(TeamConstants.NeutralQuest, UnitKind.QuestWife, qz.BanditCamp.X, qz.BanditCamp.Z, 0f);
            _samuraiQuest.WifeUnitId = wife.Id;

            for (int i = 0; i < 4; i++)
            {
                float ang = (i / 4f) * MathF.PI * 2f;
                var b = SpawnUnitEntity(TeamConstants.NeutralShumon, UnitKind.BanditRaider, qz.BanditCamp.X + MathF.Cos(ang) * 4.0f, qz.BanditCamp.Z + MathF.Sin(ang) * 4.0f, ang);
                _samuraiQuest.BanditIds.Add(b.Id);
            }
            _samuraiQuest.BanditsAlive = 4;

            // Edoia Pacifists (protected by Sunmo Shield)
            SpawnBuildingEntity(TeamConstants.NeutralEdoia, BuildingKind.Shrine, qz.EdoiaCity.X, qz.EdoiaCity.Z, 0f, true);
            SpawnBuildingEntity(TeamConstants.NeutralEdoia, BuildingKind.House, qz.EdoiaCity.X + 6f, qz.EdoiaCity.Z + 2f, 0.4f, true);
            for (int i = 0; i < 3; i++)
            {
                float ex = qz.EdoiaCity.X - 3f + i * 2.5f;
                float ez = qz.EdoiaCity.Z + 4.5f;
                var ev = SpawnUnitEntity(TeamConstants.NeutralEdoia, UnitKind.EdoiaVillager, ex, ez, 0f);
                ev.HasHomePos = true;
                ev.HomePos = new Vec2(ex, ez);
            }

            // Shumon Nomad Camp
            var sb1 = SpawnBuildingEntity(TeamConstants.NeutralShumon, BuildingKind.Stable, qz.ShumonVillage.X, qz.ShumonVillage.Z, 0f, true);
            var sb2 = SpawnBuildingEntity(TeamConstants.NeutralShumon, BuildingKind.House, qz.ShumonVillage.X - 6f, qz.ShumonVillage.Z + 2f, 0.5f, true);
            _edoiaQuest.ShumonBuildingIds.Add(sb1.Id);
            _edoiaQuest.ShumonBuildingIds.Add(sb2.Id);
            for (int i = 0; i < 5; i++)
            {
                float ang = (i / 5f) * MathF.PI * 2f;
                var sr = SpawnUnitEntity(TeamConstants.NeutralShumon, UnitKind.ShumonRider, qz.ShumonVillage.X + MathF.Cos(ang) * 5.2f, qz.ShumonVillage.Z + MathF.Sin(ang) * 5.2f, ang);
                _edoiaQuest.ShumonUnitIds.Add(sr.Id);
            }
            _edoiaQuest.ShumonRemaining = 7;
        }

        private void SpawnPeasantSettlements()
        {
            for (int i = 0; i < Map.PeasantSettlements.Count; i++)
            {
                var ps = Map.PeasantSettlements[i];
                var q = new PeasantQuestState { Id = ps.Id, SettlementName = ps.Name, X = ps.Center.X, Z = ps.Center.Z, Status = 0 };
                for (int b = 0; b < ps.Buildings.Count; b++)
                {
                    var bb = ps.Buildings[b];
                    var ent = SpawnBuildingEntity(TeamConstants.NeutralPeasants, bb.Kind, bb.X, bb.Z, bb.Rotation, true);
                    if (bb.Kind == BuildingKind.Farm)
                    {
                        ent.FoodRemaining = 500f;
                        ent.MaxFood = 500f;
                    }
                    q.BuildingIds.Add(ent.Id);
                }
                for (int p = 0; p < ps.PeasantSpawns.Count; p++)
                {
                    var pp = ps.PeasantSpawns[p];
                    var ent = SpawnUnitEntity(TeamConstants.NeutralPeasants, UnitKind.PeacefulPeasant, pp.X, pp.Z, pp.Rotation);
                    ent.HasHomePos = true;
                    ent.HomePos = new Vec2(pp.X, pp.Z);
                    q.PeasantUnitIds.Add(ent.Id);
                }
                _peasantQuests.Add(q);
            }
        }

        private void UpdateQuests(float dt)
        {
            _questAccum += dt;
            if (_questAccum >= 1.0f)
            {
                _questAccum %= 1.0f;

                // Track Shumon survival for Edoia quest -> unlock Gift of Sunmo
                if (_edoiaQuest.Phase != EdoiaQuestPhase.Completed)
                {
                    int rem = 0;
                    for (int i = 0; i < _edoiaQuest.ShumonBuildingIds.Count; i++)
                        if (_buildingById.TryGetValue(_edoiaQuest.ShumonBuildingIds[i], out var sb) && sb.Hp > 0f) rem++;
                    for (int i = 0; i < _edoiaQuest.ShumonUnitIds.Count; i++)
                        if (_unitById.TryGetValue(_edoiaQuest.ShumonUnitIds[i], out var su) && su.Hp > 0f) rem++;
                    _edoiaQuest.ShumonRemaining = rem;
                    if (rem == 0)
                    {
                        _edoiaQuest.Phase = EdoiaQuestPhase.Completed;
                        int winnerTeam = IsValidTeam(_edoiaQuest.AcceptedByTeam) ? _edoiaQuest.AcceptedByTeam : 0;
                        Players[winnerTeam].SunmoGiftUnlocked = true;
                        AdjustAlignment(winnerTeam, 90f, "Спасение племени Эдуя (+90 Кицунэ)");
                        EmitEvent(SimEventType.QuestCompleted, winnerTeam, _edoiaQuest.EdoiaCenter.X, 2f, _edoiaQuest.EdoiaCenter.Z, -1, "edoia");
                    }
                }

                // Track Bandit clearing for Samurai Wife quest
                if (_samuraiQuest.Phase == SamuraiQuestPhase.Inactive || _samuraiQuest.Phase == SamuraiQuestPhase.Active)
                {
                    int banditsAlive = 0;
                    for (int i = 0; i < _samuraiQuest.BanditIds.Count; i++)
                        if (_unitById.TryGetValue(_samuraiQuest.BanditIds[i], out var bu) && bu.Hp > 0f) banditsAlive++;
                    _samuraiQuest.BanditsAlive = banditsAlive;
                    if (banditsAlive == 0)
                    {
                        _samuraiQuest.Phase = SamuraiQuestPhase.Completed;
                        int team = IsValidTeam(_samuraiQuest.AcceptedByTeam) ? _samuraiQuest.AcceptedByTeam : 0;
                        Players[team].Resources.Gold += 350f;
                        Players[team].Resources.Food += 250f;
                        AdjustAlignment(team, 75f, "Спасение жены самурая (+75 Кицунэ)");
                        EmitEvent(SimEventType.QuestCompleted, team, _samuraiQuest.HousePos.X, 2f, _samuraiQuest.HousePos.Z, -1, "samurai");
                    }
                }
            }

            // Shumon Nomad periodic raid waves after 10 minutes (600s)
            _shumonAiAccum += dt;
            if (_shumonAiAccum >= 2.0f)
            {
                _shumonAiAccum %= 2.0f;
                if (ElapsedSeconds >= _edoiaQuest.NextRaidTime && _edoiaQuest.ShumonRemaining > 0 && SunmoPeaceTimer <= 0f)
                {
                    _edoiaQuest.NextRaidTime = ElapsedSeconds + 150f;
                    int targetTeam = _activeTeams[_rng.NextInt(_activeTeams.Length)];
                    Vec2 targetPos = Map.HasPlayerBase[targetTeam] ? Map.PlayerBases[targetTeam] : Map.PlayerBase;
                    var raiders = new List<int>(6);
                    for (int i = 0; i < _edoiaQuest.ShumonUnitIds.Count; i++)
                        if (_unitById.TryGetValue(_edoiaQuest.ShumonUnitIds[i], out var sr) && sr.Hp > 0f) raiders.Add(sr.Id);
                    if (raiders.Count > 0)
                    {
                        IssueMove(raiders, targetPos.X, targetPos.Z, true);
                        EmitEvent(SimEventType.ShumonRaid, targetTeam, targetPos.X, 2f, targetPos.Z, -1, raiders.Count.ToString());
                    }
                }
            }
        }

        // =========================================================================
        // SOLAR REVEAL BEACONS (SUNRISE BRUSH) & 3-TORII SACRED VICTORY
        // =========================================================================

        private void UpdateSolarReveals(float dt)
        {
            for (int i = SolarReveals.Count - 1; i >= 0; i--)
            {
                SolarReveals[i].TimeRemaining -= dt;
                if (SolarReveals[i].TimeRemaining <= 0f)
                    SolarReveals.RemoveAt(i);
            }
        }

        private void SpawnSacredSites()
        {
            SacredSites.Clear();
            string[] siteNames =
            {
                "Тории Инари · 稲荷",
                "Врата Аматэрасу · 天照",
                "Святилище Хатимана · 八幡",
            };

            bool IsSpotClearForSacredSite(float x, float z, float minBldgDist)
            {
                if (MathF.Abs(x) > MapData.MapHalf - 16f || MathF.Abs(z) > MapData.MapHalf - 16f) return false;
                if (Map.IsWater(x, z) || Map.SampleHeight(x, z) < 0.25f || Map.SampleNormal(x, z).Y < 0.80f) return false;
                if (!Nav.IsWorldWalkable(x, z)) return false;

                for (int t = 0; t < Map.PlayerCount; t++)
                {
                    if (!Map.HasPlayerBase[t]) continue;
                    var bp = Map.PlayerBases[t];
                    if (Hypot(x - bp.X, z - bp.Z) < 26f) return false;
                }
                for (int i = 0; i < SacredSites.Count; i++)
                {
                    if (Hypot(x - SacredSites[i].X, z - SacredSites[i].Z) < 22f) return false;
                }
                if (minBldgDist > 0f)
                {
                    for (int i = 0; i < Buildings.Count; i++)
                    {
                        var b = Buildings[i];
                        if (b.Hp <= 0f) continue;
                        if (Hypot(x - b.X, z - b.Z) < minBldgDist + b.Radius) return false;
                    }
                }
                return true;
            }

            bool TryPlaceNear(float gx, float gz, float minBldgDist, out float outX, out float outZ)
            {
                for (float rad = 0f; rad <= 18f; rad += 2.5f)
                {
                    int steps = rad == 0f ? 1 : 12;
                    for (int s = 0; s < steps; s++)
                    {
                        float ang = (s / (float)steps) * MathF.PI * 2f;
                        float cx = gx + MathF.Cos(ang) * rad;
                        float cz = gz + MathF.Sin(ang) * rad;
                        if (IsSpotClearForSacredSite(cx, cz, minBldgDist))
                        {
                            outX = cx;
                            outZ = cz;
                            return true;
                        }
                    }
                }
                outX = gx;
                outZ = gz;
                return false;
            }

            var candidates = new List<Vec2>(24);
            for (int i = 0; i < Map.ToriiSpots.Count; i++)
                candidates.Add(new Vec2(Map.ToriiSpots[i].X, Map.ToriiSpots[i].Z));

            Vec2[] symmetricAnchors =
            {
                new(0f, 0f), new(-34f, -34f), new(34f, 34f),
                new(-34f, 34f), new(34f, -34f),
                new(0f, -48f), new(0f, 48f), new(-48f, 0f), new(48f, 0f),
                new(-58f, -18f), new(58f, 18f), new(-18f, 58f), new(18f, -58f),
                new(-66f, 0f), new(66f, 0f), new(0f, -66f), new(0f, 66f),
            };
            candidates.AddRange(symmetricAnchors);

            // Pass 1: strict building clearance (9m); Pass 2: relaxed building clearance (4m) if map is crowded
            for (int pass = 0; pass < 2 && SacredSites.Count < 3; pass++)
            {
                float minBldgDist = pass == 0 ? 9f : 4f;
                for (int i = 0; i < candidates.Count && SacredSites.Count < 3; i++)
                {
                    var c = candidates[i];
                    if (TryPlaceNear(c.X, c.Z, minBldgDist, out float sx, out float sz))
                    {
                        int idx = SacredSites.Count;
                        SacredSites.Add(new SacredSiteEntity
                        {
                            Id = _nextId++,
                            X = sx,
                            Z = sz,
                            Name = siteNames[idx],
                            OwnerTeam = -1,
                            CapturingTeam = -1,
                            Progress = 0f,
                            Contested = false,
                            Radius = 7.5f,
                        });
                    }
                }
            }
        }

        private void UpdateSacredSites(float dt)
        {
            if (SacredSites.Count == 0) return;

            Span<int> present = stackalloc int[5];
            Span<bool> boosted = stackalloc bool[5];

            for (int si = 0; si < SacredSites.Count; si++)
            {
                var site = SacredSites[si];
                present.Clear();
                boosted.Clear();

                float radSq = site.Radius * site.Radius;
                for (int ui = 0; ui < Units.Count; ui++)
                {
                    var u = Units[ui];
                    if (u.Hp <= 0f || u.GarrisonedInId >= 0 || !TeamConstants.IsPlayableTeam(u.Team)) continue;
                    if (Players[u.Team].Defeated) continue;
                    if (u.Kind == UnitKind.Villager || u.Kind == UnitKind.PeacefulPeasant ||
                        u.Kind == UnitKind.EdoiaVillager || u.Kind == UnitKind.QuestWife)
                        continue;

                    float dx = u.X - site.X;
                    float dz = u.Z - site.Z;
                    if (dx * dx + dz * dz > radSq) continue;

                    present[u.Team]++;
                    if (u.Kind == UnitKind.Sohei || u.Kind == UnitKind.UesugiYamabushi ||
                        u.Kind == UnitKind.Daimyo || GameData.GetUnit(u.Kind).IsAltarHero)
                    {
                        boosted[u.Team] = true;
                    }
                }

                // Clear ownership if owning team has been defeated
                if (site.OwnerTeam >= 0 && (!TeamConstants.IsPlayableTeam(site.OwnerTeam) || Players[site.OwnerTeam].Defeated))
                {
                    site.OwnerTeam = -1;
                    site.CapturingTeam = -1;
                    site.Progress = 0f;
                }

                int teamsPresent = 0;
                int activeTeam = -1;
                for (int t = 0; t < 5; t++)
                {
                    if (present[t] > 0)
                    {
                        teamsPresent++;
                        activeTeam = t;
                    }
                }

                if (teamsPresent >= 2)
                {
                    site.Contested = true;
                }
                else if (teamsPresent == 1 && activeTeam >= 0)
                {
                    site.Contested = false;
                    float captureStep = (dt / 15f) * (boosted[activeTeam] ? 1.45f : 1.0f);

                    if (site.OwnerTeam >= 0 && site.OwnerTeam != activeTeam)
                    {
                        site.Progress = MathF.Max(0f, site.Progress - captureStep * 1.25f);
                        if (site.Progress <= 0f)
                        {
                            site.OwnerTeam = -1;
                            site.CapturingTeam = activeTeam;
                        }
                    }
                    else if (site.OwnerTeam < 0)
                    {
                        if (site.CapturingTeam >= 0 && site.CapturingTeam != activeTeam)
                        {
                            site.Progress = MathF.Max(0f, site.Progress - captureStep);
                            if (site.Progress <= 0f)
                                site.CapturingTeam = activeTeam;
                        }
                        else
                        {
                            site.CapturingTeam = activeTeam;
                            site.Progress = MathF.Min(1f, site.Progress + captureStep);
                            if (site.Progress >= 1f)
                            {
                                site.OwnerTeam = activeTeam;
                                site.CapturingTeam = -1;
                                EmitEvent(SimEventType.SacredSiteCaptured, activeTeam,
                                    site.X, Map.SampleHeight(site.X, site.Z) + 1.5f, site.Z, site.Id, site.Name);
                            }
                        }
                    }
                    else
                    {
                        site.Progress = 1f;
                        site.CapturingTeam = -1;
                    }
                }
                else
                {
                    site.Contested = false;
                    if (site.OwnerTeam < 0 && site.Progress > 0f)
                    {
                        site.Progress = MathF.Max(0f, site.Progress - dt / 25f);
                        if (site.Progress <= 0f) site.CapturingTeam = -1;
                    }
                    else if (site.OwnerTeam >= 0 && site.Progress < 1f)
                    {
                        site.Progress = MathF.Min(1f, site.Progress + dt / 15f);
                    }
                }

                // Passive Gold (+1.5/s) & Spirit (+0.6/s) trickle for uncontested owned site
                if (site.OwnerTeam >= 0 && !site.Contested && !Players[site.OwnerTeam].Defeated)
                {
                    var owner = Players[site.OwnerTeam];
                    owner.Resources.Gold += 1.5f * dt;
                    owner.Spirit = MathF.Min(owner.MaxSpirit, owner.Spirit + 0.6f * dt);
                }
            }

            // 3-Torii Sacred Victory Countdown ("Божественное Вознесение", 180s)
            // Disabled in Training, StressTest400, or single-team matches!
            if (Config.Mode == GameMode.Training || Config.Mode == GameMode.StressTest400 ||
                _activeTeams.Length < 2 || SacredSites.Count < 3)
            {
                SacredVictoryTeam = -1;
                SacredVictoryTimer = 0f;
                return;
            }

            int dominantTeam = -1;
            for (int i = 0; i < _activeTeams.Length; i++)
            {
                int t = _activeTeams[i];
                if (!TeamConstants.IsPlayableTeam(t) || Players[t].Defeated) continue;
                bool ownsAllUncontested = true;
                for (int si = 0; si < SacredSites.Count; si++)
                {
                    var s = SacredSites[si];
                    if (s.OwnerTeam != t || s.Contested || s.Progress < 1f - 1e-6f)
                    {
                        ownsAllUncontested = false;
                        break;
                    }
                }
                if (ownsAllUncontested)
                {
                    dominantTeam = t;
                    break;
                }
            }

            var anchor = SacredSites[0];
            float anchorY = Map.SampleHeight(anchor.X, anchor.Z) + 2f;

            if (dominantTeam >= 0)
            {
                if (SacredVictoryTeam != dominantTeam)
                {
                    if (SacredVictoryTeam >= 0)
                        EmitEvent(SimEventType.SacredVictoryBroken, SacredVictoryTeam, anchor.X, anchorY, anchor.Z, -1, "");
                    SacredVictoryTeam = dominantTeam;
                    SacredVictoryTimer = 180f;
                    EmitEvent(SimEventType.SacredVictoryStarted, dominantTeam, anchor.X, anchorY, anchor.Z, -1, "180");
                }
                else if (Winner < 0)
                {
                    SacredVictoryTimer = MathF.Max(0f, SacredVictoryTimer - dt);
                    if (SacredVictoryTimer <= 0f)
                    {
                        Winner = dominantTeam;
                        VictoryReason = "sacred";
                    }
                }
            }
            else if (SacredVictoryTeam >= 0)
            {
                int prevTeam = SacredVictoryTeam;
                SacredVictoryTeam = -1;
                SacredVictoryTimer = 0f;
                EmitEvent(SimEventType.SacredVictoryBroken, prevTeam, anchor.X, anchorY, anchor.Z, -1, "");
            }
        }
    }
}
