using System;
using System.Collections.Generic;

namespace KamisOfSengoku.Sim
{
    public sealed partial class RtsSimulation
    {
        // =========================================================================
        // TREASURE SHRINES & YOKAI GUARDIANS
        // =========================================================================

        private bool IsSpotSafeForTreasureOrHostile(float cx, float cz, float minBaseDist, float minVillageDist, bool checkNonHostileUnits = true)
        {
            if (MathF.Abs(cx) > MapData.MapHalf - 8f || MathF.Abs(cz) > MapData.MapHalf - 8f)
                return false;
            for (int t = 0; t < Map.PlayerBases.Length; t++)
            {
                if (!Map.HasPlayerBase[t]) continue;
                var bp = Map.PlayerBases[t];
                if (Hypot(bp.X - cx, bp.Z - cz) < minBaseDist) return false;
            }
            if (Hypot(Map.QuestZones.SamuraiHouse.X - cx, Map.QuestZones.SamuraiHouse.Z - cz) < minVillageDist) return false;
            if (Hypot(Map.QuestZones.EdoiaCity.X - cx, Map.QuestZones.EdoiaCity.Z - cz) < minVillageDist) return false;
            for (int pi = 0; pi < Map.PeasantSettlements.Count; pi++)
            {
                var ps = Map.PeasantSettlements[pi];
                if (Hypot(ps.Center.X - cx, ps.Center.Z - cz) < minVillageDist) return false;
                for (int bi = 0; bi < ps.Buildings.Count; bi++)
                    if (Hypot(ps.Buildings[bi].X - cx, ps.Buildings[bi].Z - cz) < minVillageDist * 0.85f) return false;
            }
            for (int ei = 0; ei < Map.NeutralEnterprises.Count; ei++)
            {
                var ent = Map.NeutralEnterprises[ei];
                if (Hypot(ent.Center.X - cx, ent.Center.Z - cz) < minVillageDist) return false;
                if (ent.HasHelperHouse && Hypot(ent.HelperHousePos.X - cx, ent.HelperHousePos.Z - cz) < minVillageDist) return false;
            }
            for (int b = 0; b < Buildings.Count; b++)
            {
                var bld = Buildings[b];
                if (bld.Hp <= 0f) continue;
                float reqD = TeamConstants.IsPlayableTeam(bld.Team) ? minBaseDist : minVillageDist;
                if (Hypot(bld.X - cx, bld.Z - cz) < reqD) return false;
            }
            if (checkNonHostileUnits)
            {
                for (int ui = 0; ui < Units.Count; ui++)
                {
                    var u = Units[ui];
                    if (u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                    if (u.Team == TeamConstants.NeutralShumon) continue;
                    float uReq = TeamConstants.IsPlayableTeam(u.Team) ? MathF.Min(minBaseDist * 0.85f, 30f) : 14f;
                    if (Hypot(u.X - cx, u.Z - cz) < uReq) return false;
                }
            }
            return true;
        }

        private bool TryFindClearNonBuildingSpot(float originX, float originZ, float uRadius, float minBldgPad, out float outX, out float outZ)
        {
            bool IsClear(float x, float z)
            {
                if (MathF.Abs(x) > MapData.MapHalf - 4f || MathF.Abs(z) > MapData.MapHalf - 4f) return false;
                if (Map.IsWater(x, z) || Map.SampleHeight(x, z) < 0.2f || !Nav.IsWorldWalkable(x, z)) return false;
                for (int bi = 0; bi < Buildings.Count; bi++)
                {
                    var b = Buildings[bi];
                    if (b.Hp <= 0f || b.Kind == BuildingKind.Farm) continue;
                    if (b.Kind == BuildingKind.Gate && b.IsConstructed && !b.GateLocked) continue;
                    if (Hypot(b.X - x, b.Z - z) < b.Radius + uRadius + minBldgPad) return false;
                }
                return IsSpotClearOfSolidBuildings(x, z, uRadius + MathF.Min(minBldgPad, 0.85f));
            }

            float ox = Math.Clamp(originX, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
            float oz = Math.Clamp(originZ, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
            if (IsClear(ox, oz))
            {
                outX = ox; outZ = oz;
                return true;
            }
            for (float r = 1.5f; r <= 18f; r += 1.5f)
            {
                for (int s = 0; s < 16; s++)
                {
                    float ang = (s / 16f) * MathF.PI * 2f;
                    float cx = Math.Clamp(ox + MathF.Cos(ang) * r, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                    float cz = Math.Clamp(oz + MathF.Sin(ang) * r, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                    if (IsClear(cx, cz))
                    {
                        outX = cx; outZ = cz;
                        return true;
                    }
                }
            }
            var cell = Map.WorldToCell(ox, oz);
            if (Nav.TryFindNearestWalkableCell(cell.cx, cell.cz, out int wcx, out int wcz, 18))
            {
                var w = Map.CellToWorld(wcx, wcz);
                outX = Math.Clamp(w.X, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                outZ = Math.Clamp(w.Z, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                return true;
            }
            outX = ox; outZ = oz;
            return false;
        }

        private void SpawnTreasuresAndGuardians()
        {
            var specs = new (TreasureKind kind, string name, string kanji, string desc, float gx, float gz, NatureKind[] guardians, Resources res, float spirit, UnitKind? unit, int unitCount)[]
            {
                (TreasureKind.ChestKoban, "Сундук Кобан", "小判箱", "Древняя казна: +260 золота и +100 дерева.", -36f, 42f, new[] { NatureKind.Kappa }, new Resources(100, 0, 260, 0), 0f, null, 0),
                (TreasureKind.SacredSakuraReliquary, "Реликварий Сакуры", "桜の社", "Священный ларец: +240 риса и +75 Духа.", -72f, 4f, new[] { NatureKind.Kitsune }, new Resources(0, 240, 0, 0), 75f, null, 0),
                (TreasureKind.ShogunArmory, "Арсенал Сёгуна", "武具庫", "Тайник с доспехами: +160 золота, +140 камня и 2 самурая.", 4f, -6f, new[] { NatureKind.Oni, NatureKind.Tengu }, new Resources(0, 0, 160, 140), 0f, UnitKind.Samurai, 2),
                (TreasureKind.KamiTalisman, "Алтарь Офуда", "御札壇", "Храм горных духов: +110 Духа и +180 золота.", 42f, 54f, new[] { NatureKind.Tengu }, new Resources(0, 0, 180, 0), 110f, null, 0),
                (TreasureKind.JadePagoda, "Нефритовая ступа", "翡翠塔", "Реликвия: +180 дерева, +180 риса и +180 золота.", -38f, -54f, new[] { NatureKind.Oni }, new Resources(180, 180, 180, 0), 0f, null, 0),
                (TreasureKind.ChestKoban, "Сокровищница у переправы", "秘宝蔵", "Клад речного стража: +220 золота, +120 камня, +50 Духа.", 38f, -38f, new[] { NatureKind.Kitsune, NatureKind.Kappa }, new Resources(0, 0, 220, 120), 50f, null, 0),
            };

            Vec2[] fallbackWildernessAnchors =
            {
                new(0f, 0f), new(-78f, -78f), new(78f, 78f), new(-78f, 78f), new(78f, -78f),
                new(0f, -96f), new(0f, 96f), new(-96f, 0f), new(96f, 0f),
                new(-136f, -30f), new(136f, 30f), new(-30f, -136f), new(30f, 136f),
            };

            bool IsTreasureSpotValid(float cx, float cz)
            {
                if (Map.IsWater(cx, cz) || Map.IsOnBridge(cx, cz, 4.0f) || Map.SampleHeight(cx, cz) < 0.35f || Map.SampleNormal(cx, cz).Y < 0.85f) return false;
                if (!IsSpotSafeForTreasureOrHostile(cx, cz, 36.0f, 18.0f)) return false;
                for (int r = 0; r < Resources.Count; r++)
                    if (Hypot(Resources[r].X - cx, Resources[r].Z - cz) < 3.6f) return false;
                for (int t = 0; t < Treasures.Count; t++)
                    if (Hypot(Treasures[t].X - cx, Treasures[t].Z - cz) < 18f) return false;
                for (int si = 0; si < SacredSites.Count; si++)
                    if (Hypot(SacredSites[si].X - cx, SacredSites[si].Z - cz) < 18f) return false;
                return true;
            }

            for (int idx = 0; idx < specs.Length; idx++)
            {
                var spec = specs[idx];
                float tx = spec.gx, tz = spec.gz;
                bool found = false;
                for (float rad = 0f; rad <= 42f && !found; rad += 3.0f)
                {
                    int steps = rad == 0f ? 1 : 16;
                    for (int s = 0; s < steps; s++)
                    {
                        float ang = (s / (float)steps) * MathF.PI * 2f + idx * 0.7f;
                        float cx = Math.Clamp(spec.gx + MathF.Cos(ang) * rad, -MapData.MapHalf + 10f, MapData.MapHalf - 10f);
                        float cz = Math.Clamp(spec.gz + MathF.Sin(ang) * rad, -MapData.MapHalf + 10f, MapData.MapHalf - 10f);
                        if (IsTreasureSpotValid(cx, cz)) { tx = cx; tz = cz; found = true; break; }
                    }
                }
                if (!found)
                {
                    for (int fa = 0; fa < fallbackWildernessAnchors.Length && !found; fa++)
                    {
                        var anc = fallbackWildernessAnchors[(idx * 3 + fa) % fallbackWildernessAnchors.Length];
                        for (float rad = 0f; rad <= 24f && !found; rad += 4.0f)
                        {
                            int steps = rad == 0f ? 1 : 12;
                            for (int s = 0; s < steps; s++)
                            {
                                float ang = (s / (float)steps) * MathF.PI * 2f;
                                float cx = Math.Clamp(anc.X + MathF.Cos(ang) * rad, -MapData.MapHalf + 10f, MapData.MapHalf - 10f);
                                float cz = Math.Clamp(anc.Z + MathF.Sin(ang) * rad, -MapData.MapHalf + 10f, MapData.MapHalf - 10f);
                                if (IsTreasureSpotValid(cx, cz)) { tx = cx; tz = cz; found = true; break; }
                            }
                        }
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
                    float gx = tx, gz = tz;
                    bool foundG = false;
                    for (int tryOff = 0; tryOff < 16 && !foundG; tryOff++)
                    {
                        float ang = gAng + tryOff * (MathF.PI / 8f);
                        float cx = Math.Clamp(tx + MathF.Cos(ang) * 2.8f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                        float cz = Math.Clamp(tz + MathF.Sin(ang) * 2.8f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                        if (!Map.IsWater(cx, cz) && Map.SampleHeight(cx, cz) >= 0.25f &&
                            IsSpotSafeForTreasureOrHostile(cx, cz, 34.0f, 15.0f, checkNonHostileUnits: false))
                        {
                            gx = cx; gz = cz; gAng = ang; foundG = true;
                        }
                    }
                    if (!foundG)
                    {
                        // Nudge outward toward map center from treasure if offset was near boundary/base
                        float toCenLen = Hypot(-tx, -tz);
                        if (toCenLen > 1f)
                        {
                            float cx = Math.Clamp(tx + (-tx / toCenLen) * 2.2f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                            float cz = Math.Clamp(tz + (-tz / toCenLen) * 2.2f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                            if (!Map.IsWater(cx, cz) && IsSpotSafeForTreasureOrHostile(cx, cz, 34.0f, 15.0f, checkNonHostileUnits: false))
                            {
                                gx = cx; gz = cz;
                            }
                        }
                    }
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

            float next = Math.Clamp(player.Alignment + delta, -600f, 600f);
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
                    if (tier == 100) { player.Resources.Food += 200f; player.Resources.Wood += 180f; }
                    else if (tier == 300) SpawnBonusUnits(UnitKind.Sohei, 3, player.KitsuneBonusUnitIds);
                    else if (tier == 500)
                    {
                        player.Resources.Gold += 350f;
                        SpawnBonusUnits(UnitKind.UesugiYamabushi, 2, player.KitsuneBonusUnitIds);
                        SpawnBonusUnits(UnitKind.Samurai, 2, player.KitsuneBonusUnitIds);
                        RecomputePopulation(team);
                    }
                    EmitEvent(SimEventType.KarmaShift, team, basePos.X, Map.SampleHeight(basePos.X, basePos.Z) + 1.5f, basePos.Z, -1, $"kitsune_up:{tier}");
                }
                else if (kitsuneScore < tier && hasK)
                {
                    player.KitsuneGrantedTiers.Remove(tier);
                    if (tier == 100) { player.Resources.Food = MathF.Max(0f, player.Resources.Food - 200f); player.Resources.Wood = MathF.Max(0f, player.Resources.Wood - 180f); }
                    else if (tier == 300) DefectUnits(player.KitsuneBonusUnitIds, UnitKind.Sohei);
                    else if (tier == 500)
                    {
                        player.Resources.Gold = MathF.Max(0f, player.Resources.Gold - 350f);
                        DefectUnits(player.KitsuneBonusUnitIds, UnitKind.UesugiYamabushi);
                        RecomputePopulation(team);
                    }
                    EmitEvent(SimEventType.KarmaShift, team, basePos.X, Map.SampleHeight(basePos.X, basePos.Z) + 1.5f, basePos.Z, -1, $"kitsune_down:{tier}");
                }

                bool hasO = player.OniGrantedTiers.Contains(tier);
                if (oniScore >= tier && !hasO)
                {
                    player.OniGrantedTiers.Add(tier);
                    if (tier == 100) { player.Resources.Gold += 200f; player.Resources.Stone += 140f; }
                    else if (tier == 300) SpawnBonusUnits(UnitKind.Samurai, 3, player.OniBonusUnitIds);
                    else if (tier == 500)
                    {
                        player.Resources.Gold += 350f;
                        player.DemonCap = 20;
                        SpawnBonusUnits(UnitKind.DemonJorogumo, 1, player.OniBonusUnitIds);
                        SpawnBonusUnits(UnitKind.DemonOndeko, 1, player.OniBonusUnitIds);
                        SpawnBonusUnits(UnitKind.DemonSuuiba, 1, player.OniBonusUnitIds);
                    }
                    EmitEvent(SimEventType.KarmaShift, team, basePos.X, Map.SampleHeight(basePos.X, basePos.Z) + 1.5f, basePos.Z, -1, $"oni_up:{tier}");
                }
                else if (oniScore < tier && hasO)
                {
                    player.OniGrantedTiers.Remove(tier);
                    if (tier == 100) { player.Resources.Gold = MathF.Max(0f, player.Resources.Gold - 200f); player.Resources.Stone = MathF.Max(0f, player.Resources.Stone - 140f); }
                    else if (tier == 300) DefectUnits(player.OniBonusUnitIds, UnitKind.Samurai);
                    else if (tier == 500)
                    {
                        player.Resources.Gold = MathF.Max(0f, player.Resources.Gold - 350f);
                        player.DemonCap = 15;
                        DefectUnits(player.OniBonusUnitIds, UnitKind.DemonSuuiba);
                        EnforceDemonCapForTeam(team);
                    }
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
            float kitsuneBrushMult = player.Alignment >= 400f ? 0.80f : 1.0f;
            float effCost = MathF.Round(power.SpiritCost * GameData.GetCiv(player.Civ).Modifiers.BrushCostMultiplier * kitsuneBrushMult);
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
                    if (AreTeamsAllied(team, u.Team) && u.Hp > 0f)
                    {
                        u.Hp = MathF.Min(u.MaxHp, u.Hp + 150f);
                        u.BuffTimer = MathF.Max(u.BuffTimer, 12f);
                    }
                    else continue;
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
                Fog.Update(0f, Units, Buildings, true, SolarReveals, ComputeAlliedMasks());

                for (int k = 0; k < _brushTargets.Count; k++)
                {
                    var u = _brushTargets[k];
                    if (u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                    if (AreTeamsAllied(team, u.Team))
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
                if (AreTeamsAllied(team, u.Team))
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

        public const int MaxAltarHeroesPerClan = 2;

        public int CountActiveOrQueuedAltarHeroes(int team)
        {
            int count = 0;
            for (int i = 0; i < Units.Count; i++)
                if (Units[i].Team == team && Units[i].Hp > 0f && GameData.GetUnit(Units[i].Kind).IsAltarHero) count++;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team != team || b.Hp <= 0f) continue;
                for (int q = 0; q < b.Queue.Count; q++)
                    if (b.Queue[q].Kind == ProductionKind.Unit && GameData.GetUnit((UnitKind)b.Queue[q].ItemId).IsAltarHero) count++;
            }
            return count;
        }

        public bool HasActiveOrQueuedAltarHero(int team) => CountActiveOrQueuedAltarHeroes(team) > 0;

        private void ApplyHeroLevelStats(UnitEntity u, int level, bool refillVitals)
        {
            level = Math.Clamp(level, 1, 10);
            u.HeroLevel = level;
            int lvlOffset = level - 1;
            u.HeroXpNext = 260f + lvlOffset * 180f + lvlOffset * lvlOffset * 45f;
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
                        if (AreTeamsAllied(team, ally.Team) && ally.Hp > 0f)
                        {
                            ally.Hp = MathF.Min(ally.MaxHp, ally.Hp + instantHeal);
                            ally.RegenOrbTimer = MathF.Max(ally.RegenOrbTimer, 10f);
                            ally.RegenOrbTickTimer = 0.5f;
                        }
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
                        if (AreTeamsAllied(team, ally.Team) && ally.Hp > 0f)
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
                if (slot == 1) // Kansai Fireball (Devastating splash + 6.5s intense Dragon Fireball burn at 16 DPS!)
                {
                    float tx = Math.Clamp(targetX, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float tz = Math.Clamp(targetZ, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float dx = tx - hero.X, dz = tz - hero.Z;
                    float dist = Hypot(dx, dz);
                    if (dist > 18.5f && dist > 0.01f) { tx = hero.X + (dx / dist) * 18.5f; tz = hero.Z + (dz / dist) * 18.5f; }
                    hero.Rotation = MathF.Atan2(tx - hero.X, tz - hero.Z);
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[1] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.HeroCastAnimState = UnitAnimState.CastSlam;
                    hero.HeroCastAnimTimer = 0.72f;
                    float mouthY = hero.Y + (IsUnitFlying(hero) ? 3.5f : 2.15f);
                    SpawnProjectile(ProjectileKind.DragonFireball, team, 135f + lvl * 18f, DamageType.Spirit, 48f, 4.6f,
                        new Vec3(hero.X + MathF.Sin(hero.Rotation) * 1.9f, mouthY, hero.Z + MathF.Cos(hero.Rotation) * 1.9f),
                        new Vec3(tx, Map.SampleHeight(tx, tz) + 0.5f, tz), -1, PendingTargetType.Ground, 19.5f, 1.4f,
                        isFlaming: true, effectBurn: 6.5f, knockback: 3.4f, sourceUnitId: hero.Id);
                    EmitEvent(SimEventType.HeroDragonFireball, team, hero.X, mouthY, hero.Z, hero.Id);
                    return true;
                }
                if (slot == 2) // Hail of Arrows — Long-range 38m volley from Shiro AND nearby allied archers!
                {
                    float tx = Math.Clamp(targetX, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float tz = Math.Clamp(targetZ, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float dxT = tx - hero.X, dzT = tz - hero.Z;
                    float distT = Hypot(dxT, dzT);
                    if (distT > 38.0f && distT > 0.01f)
                    {
                        tx = hero.X + (dxT / distT) * 38.0f;
                        tz = hero.Z + (dzT / distT) * 38.0f;
                        distT = 38.0f;
                    }

                    hero.Rotation = MathF.Atan2(tx - hero.X, tz - hero.Z);
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[2] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.AnimState = UnitAnimState.Attack;
                    hero.AttackCooldown = MathF.Max(hero.AttackCooldown, 0.78f);
                    hero.AttackReleaseTimer = 0.36f;

                    bool useFireArrows = Players[team].Age >= 3;
                    var arrowKind = ProjectileKind.Arrow;
                    float shiroLaunchY = hero.Y + (IsUnitFlying(hero) ? 3.2f : (hero.ShiroDismountedTimer > 0.05f ? 1.55f : 2.25f));

                    // Collect Shiro + ALL nearby allied archers of ANY archer/bow type within 24m!
                    var shooters = new List<UnitEntity>(12) { hero };
                    _spatial.QueryRadius(hero.X, hero.Z, 24.0f, Units, _brushScratch);
                    CopySpatialUnits(_brushScratch, _brushTargets);
                    for (int k = 0; k < _brushTargets.Count && shooters.Count < 11; k++)
                    {
                        var ally = _brushTargets[k];
                        if (ally.Team != team || ally.Hp <= 0f || ally.GarrisonedInId >= 0 || ally.Id == hero.Id) continue;
                        var aStats = GameData.GetUnit(ally.Kind);
                        bool isAnyArcher = aStats.HasClass(ArmorClass.Archer) ||
                            aStats.ProjectileKind == ProjectileKind.Arrow ||
                            ally.Kind == UnitKind.Yumi || ally.Kind == UnitKind.OdaTanegashima || ally.Kind == UnitKind.Teppo;
                        if (isAnyArcher)
                        {
                            ally.Rotation = MathF.Atan2(tx - ally.X, tz - ally.Z);
                            ally.AnimState = UnitAnimState.Attack;
                            ally.AttackCooldown = MathF.Max(ally.AttackCooldown, 0.68f);
                            ally.AttackReleaseTimer = 0.36f;
                            shooters.Add(ally);
                        }
                    }

                    int totalArrows = 0;
                    float perArrowDmg = MathF.Max(8f, 11f + MathF.Floor((lvl - 1) * 1.4f));
                    float distRatio = Math.Clamp(distT / 18.0f, 0.9f, 2.15f);
                    for (int sIdx = 0; sIdx < shooters.Count; sIdx++)
                    {
                        var shooter = shooters[sIdx];
                        int volleyCount = shooter.Id == hero.Id ? 7 : 3;
                        float launchY = shooter.Id == hero.Id ? shiroLaunchY : (shooter.Y + 1.55f);
                        float fwdX = MathF.Sin(shooter.Rotation);
                        float fwdZ = MathF.Cos(shooter.Rotation);
                        EmitEvent(useFireArrows ? SimEventType.FireArrowFired : SimEventType.ArrowFired,
                            team, shooter.X + fwdX * 0.45f, launchY, shooter.Z + fwdZ * 0.45f, shooter.Id, "arrow_rain");

                        for (int a = 0; a < volleyCount && totalArrows < 36; a++)
                        {
                            float ang = _rng.NextFloat() * MathF.PI * 2f;
                            float rad = MathF.Sqrt(_rng.NextFloat()) * 5.35f;
                            float lx = Math.Clamp(tx + MathF.Cos(ang) * rad, -MapData.MapHalf + 1.5f, MapData.MapHalf - 1.5f);
                            float lz = Math.Clamp(tz + MathF.Sin(ang) * rad, -MapData.MapHalf + 1.5f, MapData.MapHalf - 1.5f);
                            float ly = Map.SampleHeight(lx, lz) + 0.12f;

                            // Distance-scaled ballistic arc & velocity so 38m volleys soar gracefully and land crisply!
                            float startOff = (a - volleyCount * 0.5f) * 0.18f;
                            float startX = shooter.X + fwdX * 0.48f - fwdZ * startOff;
                            float startZ = shooter.Z + fwdZ * 0.48f + fwdX * startOff;
                            float spd = (16.5f + _rng.NextFloat() * 4.5f) * MathF.Sqrt(distRatio);
                            float arcH = (5.4f + _rng.NextFloat() * 3.4f) * Math.Clamp(0.82f + distRatio * 0.42f, 0.9f, 1.75f);
                            float curve = (_rng.NextFloat() - 0.5f) * 1.15f;

                            SpawnProjectile(
                                arrowKind, team,
                                SunmoPeaceTimer > 0f ? 0f : perArrowDmg,
                                DamageType.Pierce,
                                bonusVsBldg: -perArrowDmg * 0.55f,
                                splashRadius: 1.95f,
                                startPos: new Vec3(startX, launchY + _rng.NextFloat() * 0.35f, startZ),
                                targetPos: new Vec3(lx, ly, lz),
                                targetId: -1,
                                targetType: PendingTargetType.Ground,
                                speed: spd,
                                arcHeight: arcH,
                                isFlaming: useFireArrows,
                                curveOffset: curve,
                                effectBurn: useFireArrows ? 2.5f : 0f,
                                sourceUnitId: hero.Id
                            );
                            totalArrows++;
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

            // ---------------- HERO: TANZEN (DEMON HUNTER) ----------------
            if (hero.Kind == UnitKind.HeroTanzen)
            {
                if (slot == 0) // Waterfall Decapitation Leap (0.5s windup -> double-damage leap + 100% Demon decapitation)
                {
                    UnitEntity? tgtDemon = null;
                    if (targetUnitId >= 0 && _unitById.TryGetValue(targetUnitId, out var hoveredU) &&
                        AreTeamsHostile(team, hoveredU.Team) && hoveredU.Hp > 0f && hoveredU.GarrisonedInId < 0)
                    {
                        tgtDemon = hoveredU;
                    }
                    else
                    {
                        float bestD = 5.0f;
                        _spatial.QueryRadius(targetX, targetZ, 5.0f, Units, _brushScratch);
                        CopySpatialUnits(_brushScratch, _brushTargets);
                        for (int k = 0; k < _brushTargets.Count; k++)
                        {
                            var cand = _brushTargets[k];
                            if (!AreTeamsHostile(team, cand.Team) || cand.Hp <= 0f || cand.GarrisonedInId >= 0) continue;
                            float d = Hypot(cand.X - targetX, cand.Z - targetZ);
                            if (IsDemonUnit(cand)) d *= 0.45f; // Strongly prioritize demons near cursor
                            if (d < bestD) { bestD = d; tgtDemon = cand; }
                        }
                    }

                    float lx = tgtDemon != null ? tgtDemon.X : targetX;
                    float lz = tgtDemon != null ? tgtDemon.Z : targetZ;
                    float dxL = lx - hero.X, dzL = lz - hero.Z;
                    float distL = Hypot(dxL, dzL);
                    if (distL > 13.5f && distL > 0.01f)
                    {
                        lx = hero.X + (dxL / distL) * 13.5f;
                        lz = hero.Z + (dzL / distL) * 13.5f;
                    }
                    lx = Math.Clamp(lx, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                    lz = Math.Clamp(lz, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);

                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[0] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.Waypoints.Clear();
                    hero.Vx = 0f; hero.Vz = 0f;
                    if (distL > 0.05f) hero.Rotation = MathF.Atan2(lx - hero.X, lz - hero.Z);
                    hero.TanzenLeapWindupTimer = 0.50f;
                    hero.TanzenLeapTargetId = tgtDemon?.Id ?? -1;
                    hero.TanzenLeapEndX = lx;
                    hero.TanzenLeapEndZ = lz;
                    hero.TanzenLeapIsSkill1 = true;
                    EmitEvent(SimEventType.HeroTanzenWindup, team, hero.X, hero.Y + 0.9f, hero.Z, hero.Id);
                    return true;
                }
                if (slot == 1) // Whirlpool Blade Fury (4.2s spinning AoE + 100% projectile deflection)
                {
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[1] = meta.Cooldown * cdMult;
                    hero.TanzenSpinTimer = 4.2f;
                    hero.TanzenSpinTickTimer = 0.02f;
                    EmitEvent(SimEventType.HeroTanzenSpin, team, hero.X, hero.Y + 0.9f, hero.Z, hero.Id, hero.TanzenDemonBloodTimer > 0f ? "blood" : "");
                    return true;
                }
                if (slot == 2) // Great Wave Tsunami (sweeping river tsunami: light dmg + 2s stun + pushback)
                {
                    float dxT = targetX - hero.X, dzT = targetZ - hero.Z;
                    float lenT = Hypot(dxT, dzT);
                    float dirX = lenT > 0.25f ? dxT / lenT : MathF.Sin(hero.Rotation);
                    float dirZ = lenT > 0.25f ? dzT / lenT : MathF.Cos(hero.Rotation);
                    hero.Rotation = MathF.Atan2(dirX, dirZ);
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[2] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.HeroCastAnimState = UnitAnimState.CastSlam;
                    hero.HeroCastAnimTimer = 0.55f;

                    bool isBlood = hero.TanzenDemonBloodTimer > 0f;
                    float wx = Math.Clamp(hero.X + dirX * 1.4f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float wz = Math.Clamp(hero.Z + dirZ * 1.4f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    TsunamiWaves.Add(new TsunamiWaveEntity
                    {
                        Id = _nextId++, Team = team, CasterUnitId = hero.Id,
                        X = wx, Y = Map.SampleHeight(wx, wz), Z = wz,
                        DirX = dirX, DirZ = dirZ, Width = 8.4f,
                        Age = 0f, MaxLife = 1.55f, Speed = 13.0f,
                        Damage = 44f + lvl * 5f, IsBlood = isBlood,
                    });
                    EmitEvent(SimEventType.HeroTanzenTsunami, team, wx, Map.SampleHeight(wx, wz) + 0.9f, wz, hero.Id, isBlood ? "blood" : "");
                    return true;
                }
                // Slot 3: ULT Blood of Mujin (15s half-demon surge, CD 110s, random human devour every 3.5s)
                hero.HeroMana -= meta.ManaCost;
                hero.HeroSkillCooldowns[3] = meta.Cooldown * cdMult;
                CancelPendingAttack(hero);
                hero.HeroCastAnimState = UnitAnimState.CastSummon;
                hero.HeroCastAnimTimer = 0.80f;
                const float bonusHp = 350f;
                if (hero.TanzenDemonBloodTimer <= 0f)
                {
                    hero.MaxHp += bonusHp;
                    hero.TanzenBloodBonusHp = bonusHp;
                }
                hero.TanzenDemonBloodTimer = 15.0f;
                hero.TanzenBloodEatTimer = 3.5f;
                hero.Hp = MathF.Min(hero.MaxHp, hero.Hp + 220f);
                EmitEvent(SimEventType.HeroTanzenBloodUlt, team, hero.X, hero.Y + 1.1f, hero.Z, hero.Id);
                return true;
            }

            // ---------------- HERO: YUKIHIME (FROST EMPRESS) ----------------
            if (hero.Kind == UnitKind.HeroYukihime)
            {
                if (slot == 0) // Slot 0: Glacial Lance (15m line x 2.4m half-width -> 105 Spirit dmg + 2.0s freeze/stun + 4.0s slow)
                {
                    float dirX = MathF.Sin(hero.Rotation), dirZ = MathF.Cos(hero.Rotation);
                    float dx = targetX - hero.X, dz = targetZ - hero.Z;
                    float len = Hypot(dx, dz);
                    if (len > 0.35f) { dirX = dx / len; dirZ = dz / len; }
                    hero.Rotation = MathF.Atan2(dirX, dirZ);
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[0] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.HeroCastAnimState = UnitAnimState.CastSlam;
                    hero.HeroCastAnimTimer = 0.45f;

                    const float lanceLen = 15.0f;
                    const float lanceHalfW = 2.4f;
                    float perpX = -dirZ, perpZ = dirX;
                    float dmg = 105f + (lvl - 1) * 14f;
                    _spatial.QueryRadius(hero.X + dirX * (lanceLen * 0.5f), hero.Z + dirZ * (lanceLen * 0.5f), lanceLen * 0.65f + lanceHalfW, Units, _sunScratch);
                    CopySpatialUnits(_sunScratch, _sunTargets);
                    for (int k = 0; k < _sunTargets.Count; k++)
                    {
                        var u = _sunTargets[k];
                        if (u.Hp <= 0f || u.GarrisonedInId >= 0 || !AreTeamsHostile(team, u.Team)) continue;
                        float relX = u.X - hero.X, relZ = u.Z - hero.Z;
                        float along = relX * dirX + relZ * dirZ;
                        float across = MathF.Abs(relX * perpX + relZ * perpZ);
                        if (along >= -0.8f && along <= lanceLen + u.Radius && across <= lanceHalfW + u.Radius)
                        {
                            ApplyDamageToUnit(u, dmg, DamageType.Spirit, team, 0.32f, false, hero.Id);
                            if (u.Hp > 0f && u.InvulnerableTimer <= 0f)
                            {
                                u.FreezeTimer = MathF.Max(u.FreezeTimer, 2.0f);
                                u.StunTimer = MathF.Max(u.StunTimer, 2.0f);
                                u.SlowTimer = MathF.Max(u.SlowTimer, 4.0f);
                            }
                        }
                    }
                    float tipX = Math.Clamp(hero.X + dirX * lanceLen, -MapData.MapHalf + 1.5f, MapData.MapHalf - 1.5f);
                    float tipZ = Math.Clamp(hero.Z + dirZ * lanceLen, -MapData.MapHalf + 1.5f, MapData.MapHalf - 1.5f);
                    EmitEvent(SimEventType.HeroYukihimeLance, team, hero.X + dirX * 1.2f, hero.Y + 1.1f, hero.Z + dirZ * 1.2f, hero.Id,
                        $"{tipX.ToString("F2", System.Globalization.CultureInfo.InvariantCulture)}|{tipZ.ToString("F2", System.Globalization.CultureInfo.InvariantCulture)}");
                    return true;
                }
                if (slot == 1) // Slot 1: Blizzard Ward (7.5m: -35% incoming dmg to allies & +25% spd to Yukihime for 6.5s, 65 dmg & 1.2s freeze to foes)
                {
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[1] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.HeroCastAnimState = UnitAnimState.CastSummon;
                    hero.HeroCastAnimTimer = 0.42f;

                    float dmg = 65f + (lvl - 1) * 9f;
                    _spatial.QueryRadius(hero.X, hero.Z, 7.5f, Units, _sunScratch);
                    CopySpatialUnits(_sunScratch, _sunTargets);
                    for (int k = 0; k < _sunTargets.Count; k++)
                    {
                        var u = _sunTargets[k];
                        if (u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                        if (AreTeamsAllied(team, u.Team))
                        {
                            u.FrostShieldTimer = MathF.Max(u.FrostShieldTimer, 6.5f);
                        }
                        else if (AreTeamsHostile(team, u.Team))
                        {
                            ApplyDamageToUnit(u, dmg, DamageType.Spirit, team, 0.28f, false, hero.Id);
                            if (u.Hp > 0f && u.InvulnerableTimer <= 0f)
                            {
                                u.FreezeTimer = MathF.Max(u.FreezeTimer, 1.2f);
                                u.StunTimer = MathF.Max(u.StunTimer, 1.2f);
                                u.SlowTimer = MathF.Max(u.SlowTimer, 3.5f);
                            }
                        }
                    }
                    hero.FrostShieldTimer = MathF.Max(hero.FrostShieldTimer, 6.5f);
                    EmitEvent(SimEventType.HeroYukihimeWard, team, hero.X, hero.Y + 1.0f, hero.Z, hero.Id);
                    return true;
                }
                if (slot == 2) // Slot 2: Glacier Spire Storm (persistent 5.5m blizzard zone at clamped 16m range, 6s, 28 DPS / 0.5s ticks)
                {
                    float dx = targetX - hero.X, dz = targetZ - hero.Z;
                    float len = Hypot(dx, dz);
                    float cx = len > 16f ? hero.X + (dx / len) * 16f : targetX;
                    float cz = len > 16f ? hero.Z + (dz / len) * 16f : targetZ;
                    cx = Math.Clamp(cx, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                    cz = Math.Clamp(cz, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);

                    hero.Rotation = len > 0.25f ? MathF.Atan2(dx, dz) : hero.Rotation;
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[2] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.HeroCastAnimState = UnitAnimState.CastSummon;
                    hero.HeroCastAnimTimer = 0.45f;

                    BlizzardZones.Add(new BlizzardZoneEntity
                    {
                        Id = _nextId++,
                        Team = team,
                        X = cx,
                        Z = cz,
                        Radius = 5.5f,
                        Duration = 6.0f,
                        MaxDuration = 6.0f,
                        Dps = 28f + (lvl - 1) * 4f,
                        TickAccum = 0.05f, // First tick fires immediately
                    });
                    EmitEvent(SimEventType.HeroYukihimeBlizzard, team, cx, Map.SampleHeight(cx, cz) + 0.6f, cz, hero.Id);
                    return true;
                }
                // Slot 3: ULT Absolute Zero (10.5m radius at clamped 14m range: 185 dmg to units, 90 to bldgs, 3.0s freeze/stun, 6.5s FrostBrittle)
                {
                    float dx = targetX - hero.X, dz = targetZ - hero.Z;
                    float len = Hypot(dx, dz);
                    float cx = len > 14f ? hero.X + (dx / len) * 14f : targetX;
                    float cz = len > 14f ? hero.Z + (dz / len) * 14f : targetZ;
                    cx = Math.Clamp(cx, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                    cz = Math.Clamp(cz, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);

                    hero.Rotation = len > 0.25f ? MathF.Atan2(dx, dz) : hero.Rotation;
                    hero.HeroMana -= meta.ManaCost;
                    hero.HeroSkillCooldowns[3] = meta.Cooldown * cdMult;
                    CancelPendingAttack(hero);
                    hero.HeroCastAnimState = UnitAnimState.CastSlam;
                    hero.HeroCastAnimTimer = 0.65f;

                    float unitDmg = 185f + (lvl - 1) * 22f;
                    const float zeroRad = 10.5f;
                    _spatial.QueryRadius(cx, cz, zeroRad, Units, _sunScratch);
                    CopySpatialUnits(_sunScratch, _sunTargets);
                    for (int k = 0; k < _sunTargets.Count; k++)
                    {
                        var u = _sunTargets[k];
                        if (u.Hp <= 0f || u.GarrisonedInId >= 0 || !AreTeamsHostile(team, u.Team)) continue;
                        if (u.InvulnerableTimer <= 0f)
                        {
                            u.FreezeTimer = MathF.Max(u.FreezeTimer, 3.0f);
                            u.StunTimer = MathF.Max(u.StunTimer, 3.0f);
                            u.FrostBrittleTimer = MathF.Max(u.FrostBrittleTimer, 6.5f);
                            u.SlowTimer = MathF.Max(u.SlowTimer, 6.5f);
                        }
                        ApplyDamageToUnit(u, unitDmg, DamageType.Spirit, team, 0.38f, false, hero.Id);
                    }
                    for (int bi = Buildings.Count - 1; bi >= 0; bi--)
                    {
                        var b = Buildings[bi];
                        if (b.Hp <= 0f || !AreTeamsHostile(team, b.Team)) continue;
                        if (b.Team == TeamConstants.NeutralPeasants && b.IsStormDamaged) continue;
                        if (ComputeDistanceToBuildingSurface(b, cx, cz) <= zeroRad)
                            ApplyDamageToBuilding(b, 90f, DamageType.Siege, team);
                    }
                    EmitEvent(SimEventType.HeroYukihimeZero, team, cx, Map.SampleHeight(cx, cz) + 0.8f, cz, hero.Id);
                    return true;
                }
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
                    SetTeamDialog(team, new QuestDialogPrompt
                    {
                        Id = _nextDialogId++,
                        Team = team,
                        Speaker = "Демон Онидзюцу · 陶軍",
                        Title = "Орда Терракоты",
                        Text = limitMsg,
                        QuestKind = "terracotta_limit",
                        DeclineLabel = "Понятно",
                    }, 4.5f);
                    EmitEvent(SimEventType.ToastNotice, team, hero.X, hero.Y + 1.2f, hero.Z, hero.Id, limitMsg);
                    return false;
                }

                float tdx = targetX - hero.X, tdz = targetZ - hero.Z;
                float tlen = Hypot(tdx, tdz);
                if (tlen > 0.35f)
                {
                    hero.Rotation = MathF.Atan2(tdx, tdz);
                    float clampedD = Math.Clamp(tlen, 3.0f, 10.0f);
                    hero.PendingSummonTarget = new Vec2(
                        Math.Clamp(hero.X + (tdx / tlen) * clampedD, -MapData.MapHalf + 5f, MapData.MapHalf - 5f),
                        Math.Clamp(hero.Z + (tdz / tlen) * clampedD, -MapData.MapHalf + 5f, MapData.MapHalf - 5f));
                    hero.HasPendingSummonTarget = true;
                }
                else
                {
                    hero.HasPendingSummonTarget = false;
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
            // Disciplined 2-row Qin Military Phalanx Formation (2 straight ranks x 5 columns, all facing forward!)
            float fwdX = MathF.Sin(hero.Rotation);
            float fwdZ = MathF.Cos(hero.Rotation);
            float rightX = MathF.Cos(hero.Rotation);
            float rightZ = -MathF.Sin(hero.Rotation);

            float centerX = hero.HasPendingSummonTarget
                ? hero.PendingSummonTarget.X
                : Math.Clamp(hero.X + fwdX * 4.2f, -MapData.MapHalf + 5f, MapData.MapHalf - 5f);
            float centerZ = hero.HasPendingSummonTarget
                ? hero.PendingSummonTarget.Z
                : Math.Clamp(hero.Z + fwdZ * 4.2f, -MapData.MapHalf + 5f, MapData.MapHalf - 5f);
            hero.HasPendingSummonTarget = false;

            const float colSpacing = 1.65f;
            const float rowHalfGap = 1.05f; // 2.10m crisp separation between front & back ranks

            for (int row = 0; row < 2; row++)
            {
                float rowFwdOff = row == 0 ? rowHalfGap : -rowHalfGap;
                for (int c = 0; c < 5; c++)
                {
                    int colSigned = c - 2; // -2, -1, 0, +1, +2
                    float sx = Math.Clamp(centerX + fwdX * rowFwdOff + rightX * (colSigned * colSpacing), -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                    float sz = Math.Clamp(centerZ + fwdZ * rowFwdOff + rightZ * (colSigned * colSpacing), -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                    var stat = SpawnUnitEntity(hero.Team, UnitKind.TerracottaWarrior, sx, sz, hero.Rotation);
                    stat.SummonTimer = 34f;
                    stat.SummonMaxTimer = 34f;
                    // Rank 1 emerges cleanly first, Rank 2 rises right behind -> both hold rigid Statue pose, then awaken in rolling wave!
                    float emergeDur = 0.72f + row * 0.20f + MathF.Abs(colSigned) * 0.045f;
                    stat.EmergeTimer = emergeDur;
                    stat.EmergeMaxTimer = emergeDur;
                    stat.AwakenDelay = 0.52f + row * 0.36f + MathF.Abs(colSigned) * 0.11f;
                    stat.AnimState = UnitAnimState.Emerge;
                }
            }
            EmitEvent(SimEventType.HeroTerracottaHorde, hero.Team, centerX, Map.SampleHeight(centerX, centerZ) + 0.5f, centerZ, hero.Id);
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
                        if (u.Hp > 0f) IgniteUnit(u, 4.0f, 8f, f.Team, f.SourceUnitId);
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
                        if (AreTeamsAllied(s.Team, ally.Team) && ally.Hp > 0f) ally.SolarBuffTimer = MathF.Max(ally.SolarBuffTimer, 8.0f);
                    }
                    if (strikeCount == 0) EmitEvent(SimEventType.HeroSolarZenithStrike, s.Team, s.X, s.Y - 3.5f, s.Z, s.CasterUnitId);
                }
                if (s.Age >= s.MaxLife) SolarSuns.RemoveAt(i);
            }
        }

        private void UpdateTsunamiWaves(float dt)
        {
            for (int i = TsunamiWaves.Count - 1; i >= 0; i--)
            {
                var w = TsunamiWaves[i];
                w.Age += dt;
                w.X = Math.Clamp(w.X + w.DirX * w.Speed * dt, -MapData.MapHalf + 1f, MapData.MapHalf - 1f);
                w.Z = Math.Clamp(w.Z + w.DirZ * w.Speed * dt, -MapData.MapHalf + 1f, MapData.MapHalf - 1f);
                w.Y = Map.SampleHeight(w.X, w.Z);

                float halfW = w.Width * 0.52f;
                float perpX = -w.DirZ, perpZ = w.DirX;
                _spatial.QueryRadius(w.X, w.Z, halfW + 2.4f, Units, _sunScratch);
                CopySpatialUnits(_sunScratch, _sunTargets);
                for (int k = 0; k < _sunTargets.Count; k++)
                {
                    var u = _sunTargets[k];
                    if (u.Hp <= 0f || u.GarrisonedInId >= 0 || !AreTeamsHostile(w.Team, u.Team) || w.HitUnitIds.Contains(u.Id))
                        continue;
                    float relX = u.X - w.X, relZ = u.Z - w.Z;
                    float along = relX * w.DirX + relZ * w.DirZ;
                    float across = MathF.Abs(relX * perpX + relZ * perpZ);
                    if (MathF.Abs(along) <= 2.35f + u.Radius && across <= halfW + u.Radius)
                    {
                        w.HitUnitIds.Add(u.Id);
                        float dmg = IsDemonUnit(u) ? MathF.Round(w.Damage * 1.45f) : w.Damage;
                        ApplyDamageToUnit(u, dmg, DamageType.Spirit, w.Team, 0.30f, false, w.CasterUnitId);
                        if (u.Hp > 0f && u.InvulnerableTimer <= 0f)
                        {
                            u.StunTimer = MathF.Max(u.StunTimer, 2.0f);
                            u.SlowTimer = MathF.Max(u.SlowTimer, 2.8f);
                            u.KnockVx += w.DirX * 11.8f;
                            u.KnockVz += w.DirZ * 11.8f;
                        }
                    }
                }
                if (w.Age >= w.MaxLife) TsunamiWaves.RemoveAt(i);
            }
        }

        private void UpdateBlizzardZones(float dt)
        {
            for (int i = BlizzardZones.Count - 1; i >= 0; i--)
            {
                var bz = BlizzardZones[i];
                bz.Duration -= dt;
                bz.TickAccum -= dt;
                if (bz.TickAccum <= 0f)
                {
                    bz.TickAccum += 0.5f;
                    float tickDmg = bz.Dps * 0.5f;
                    _spatial.QueryRadius(bz.X, bz.Z, bz.Radius, Units, _sunScratch);
                    CopySpatialUnits(_sunScratch, _sunTargets);
                    for (int k = 0; k < _sunTargets.Count; k++)
                    {
                        var u = _sunTargets[k];
                        if (u.Hp <= 0f || u.GarrisonedInId >= 0 || !AreTeamsHostile(bz.Team, u.Team)) continue;
                        if (u.InvulnerableTimer <= 0f)
                            u.SlowTimer = MathF.Max(u.SlowTimer, 1.6f);
                        ApplyDamageToUnit(u, tickDmg, DamageType.Spirit, bz.Team, 0.18f, false, -1);
                    }
                }
                if (bz.Duration <= 0f)
                    BlizzardZones.RemoveAt(i);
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
            BroadcastDialogToAllPlayableTeams(
                "Богиня Суньмо · 孫母",
                "Дар Суньмо активирован (30 сек)",
                "Над всей долиной Синсю разлился священный свет Суньмо! На 30 секунд прекращены все сражения (охота на животных разрешена).",
                "sunmo",
                9.0f,
                hasTarget: false,
                declineLabel: "Слава Суньмо");
            EmitEvent(SimEventType.SunmoGift, team, bp.X, Map.SampleHeight(bp.X, bp.Z) + 2f, bp.Z, -1, "30");
            return true;
        }

        public bool SummonTownGuard(int team, int buildingId = -1) => CallTownGuards(team, buildingId) > 0;

        public int CallTownGuards(int team, int buildingId = -1)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return 0;
            var p = Players[team];
            if (p.Defeated) return 0;

            BuildingEntity? tc = null;
            if (buildingId >= 0 && _buildingById.TryGetValue(buildingId, out var b) &&
                b.Team == team && b.Kind == BuildingKind.TownCenter && b.IsConstructed && b.Hp > 0f)
                tc = b;
            if (tc == null && buildingId < 0)
            {
                for (int i = 0; i < Buildings.Count; i++)
                    if (Buildings[i].Team == team && Buildings[i].Kind == BuildingKind.TownCenter && Buildings[i].IsConstructed && Buildings[i].Hp > 0f)
                    { tc = Buildings[i]; break; }
            }
            if (tc == null) return 0;

            if (p.TownGuardCooldown > 0.05f)
            {
                if (_humanTeams.Contains(team))
                {
                    EmitEvent(SimEventType.ToastNotice, team, tc.X, tc.Y + 1.8f, tc.Z, tc.Id,
                        $"Стража ещё не готова (осталось {(int)MathF.Ceiling(p.TownGuardCooldown)} сек)");
                }
                return 0;
            }

            const int guardCount = 6;
            float samRad = GameData.GetUnit(UnitKind.Samurai).Radius;
            for (int i = 0; i < guardCount; i++)
            {
                float ang = (i / (float)guardCount) * MathF.PI * 2f;
                float wantX = Math.Clamp(tc.X + MathF.Cos(ang) * (tc.Radius + 2.4f), -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                float wantZ = Math.Clamp(tc.Z + MathF.Sin(ang) * (tc.Radius + 2.4f), -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                TryFindClearNonBuildingSpot(wantX, wantZ, samRad, 0.35f, out float sx, out float sz);
                var g = SpawnUnitEntity(team, UnitKind.Samurai, sx, sz, ang);
                g.IsTownGuard = true;
                g.SummonTimer = 60f;
                g.SummonMaxTimer = 60f;
                g.BuffTimer = 60f;
                g.Stance = Stance.Aggressive;
                g.GuardPos = new Vec2(tc.X, tc.Z);
                g.HasGuardPos = true;
            }
            p.TownGuardCooldown = 300f;
            EmitEvent(SimEventType.WarCry, team, tc.X, tc.Y + 1.4f, tc.Z, tc.Id, "town_guards");
            EmitEvent(SimEventType.ToastNotice, team, tc.X, tc.Y + 2.0f, tc.Z, tc.Id,
                "Тревога! 6 стражей-самураев призваны на защиту усадьбы (60 сек)!");
            return guardCount;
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
            wife.IsCaptiveTied = true; // Visibly bound with rope to wooden stake in the Bandit Camp until rescued!
            _samuraiQuest.WifeUnitId = wife.Id;

            float banditRad = GameData.GetUnit(UnitKind.BanditRaider).Radius;
            for (int i = 0; i < 4; i++)
            {
                float ang = (i / 4f) * MathF.PI * 2f;
                TryFindClearNonBuildingSpot(qz.BanditCamp.X + MathF.Cos(ang) * 4.2f, qz.BanditCamp.Z + MathF.Sin(ang) * 4.2f, banditRad, 1.8f, out float bx, out float bz);
                var b = SpawnUnitEntity(TeamConstants.NeutralShumon, UnitKind.BanditRaider, bx, bz, ang);
                b.ShumonLastX = bx; b.ShumonLastZ = bz;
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

            // Shumon Nomad Camp (spawn riders strictly outside EVERY building footprint + 1.8m clearance!)
            var sb1 = SpawnBuildingEntity(TeamConstants.NeutralShumon, BuildingKind.Stable, qz.ShumonVillage.X, qz.ShumonVillage.Z, 0f, true);
            var sb2 = SpawnBuildingEntity(TeamConstants.NeutralShumon, BuildingKind.House, qz.ShumonVillage.X - 6f, qz.ShumonVillage.Z + 2f, 0.5f, true);
            _edoiaQuest.ShumonBuildingIds.Add(sb1.Id);
            _edoiaQuest.ShumonBuildingIds.Add(sb2.Id);
            float riderRad = GameData.GetUnit(UnitKind.ShumonRider).Radius;
            for (int i = 0; i < 5; i++)
            {
                float ang = (i / 5f) * MathF.PI * 2f;
                TryFindClearNonBuildingSpot(qz.ShumonVillage.X + MathF.Cos(ang) * 7.2f, qz.ShumonVillage.Z + MathF.Sin(ang) * 7.2f, riderRad, 1.8f, out float rx, out float rz);
                var sr = SpawnUnitEntity(TeamConstants.NeutralShumon, UnitKind.ShumonRider, rx, rz, ang);
                sr.ShumonLastX = rx; sr.ShumonLastZ = rz;
                _edoiaQuest.ShumonUnitIds.Add(sr.Id);
            }
            _edoiaQuest.ShumonRemaining = 7;
        }

        private void SpawnPeasantSettlements()
        {
            int stormCount = 0;
            for (int i = 0; i < Map.PeasantSettlements.Count; i++)
            {
                var ps = Map.PeasantSettlements[i];
                bool makeStormHamlet = stormCount < 2 && (i % 2 == 1);
                var q = new PeasantQuestState
                {
                    Id = ps.Id,
                    SettlementName = ps.Name,
                    X = ps.Center.X,
                    Z = ps.Center.Z,
                    Status = 0,
                    Title = makeStormHamlet ? $"Ураган повредил дома · {ps.Name}" : ps.Name,
                    Description = makeStormHamlet
                        ? "Непогода и сильный ветер растрескали дома мирных крестьян! Отправьте крестьян (ПКМ по повреждённым домам), чтобы починить постройки за награду (+75 дерева, +75 риса, +55 золота, +25 Кицунэ)."
                        : "Мирная долинная деревня.",
                };
                int damagedHere = 0;
                for (int b = 0; b < ps.Buildings.Count; b++)
                {
                    var bb = ps.Buildings[b];
                    var ent = SpawnBuildingEntity(TeamConstants.NeutralPeasants, bb.Kind, bb.X, bb.Z, bb.Rotation, true);
                    if (bb.Kind == BuildingKind.Farm)
                    {
                        ent.FoodRemaining = 500f;
                        ent.MaxFood = 500f;
                    }
                    else if (makeStormHamlet)
                    {
                        ent.IsStormDamaged = true;
                        ent.Hp = MathF.Round(ent.MaxHp * 0.34f);
                        damagedHere++;
                    }
                    q.BuildingIds.Add(ent.Id);
                }
                if (makeStormHamlet && damagedHere > 0)
                {
                    q.Status = 1; // Active storm-repair village quest!
                    stormCount++;
                }
                for (int p = 0; p < ps.PeasantSpawns.Count; p++)
                {
                    var pp = ps.PeasantSpawns[p];
                    var ent = SpawnUnitEntity(TeamConstants.NeutralPeasants, UnitKind.PeacefulPeasant, pp.X, pp.Z, pp.Rotation);
                    ent.HasHomePos = true;
                    ent.HomePos = new Vec2(pp.X, pp.Z);
                    ent.HomePeasantQuestId = q.Id;
                    q.PeasantUnitIds.Add(ent.Id);
                }
                _peasantQuests.Add(q);
            }
        }

        private void SpawnNeutralEnterprises()
        {
            Enterprises.Clear();
            _enterpriseById.Clear();

            for (int i = 0; i < Map.NeutralEnterprises.Count; i++)
            {
                var spec = Map.NeutralEnterprises[i];
                var ent = new NeutralEnterpriseEntity
                {
                    Id = spec.Id,
                    Kind = spec.Kind,
                    Name = spec.Name,
                    Description = spec.Description,
                    X = spec.Center.X,
                    Z = spec.Center.Z,
                    Status = 0,
                    AlliedTeam = -1,
                    ResourceRemaining = NeutralEnterpriseEntity.DefaultEnterpriseReserve,
                    MaxResource = NeutralEnterpriseEntity.DefaultEnterpriseReserve,
                    TaskKind = spec.TaskKind,
                    ReqWood = spec.ReqWood,
                    ReqFood = spec.ReqFood,
                    ReqStone = spec.ReqStone,
                    ReqGold = spec.ReqGold,
                    ThreatCenter = spec.ThreatCenter,
                };

                var mainB = SpawnBuildingEntity(TeamConstants.NeutralPeasants, spec.MainBuildingKind, spec.Center.X, spec.Center.Z, spec.Rotation, true);
                mainB.EnterpriseId = ent.Id;
                ent.MainBuildingId = mainB.Id;
                ent.BuildingIds.Add(mainB.Id);

                BuildingEntity? helperHouse = null;
                if (spec.HasHelperHouse)
                {
                    helperHouse = SpawnBuildingEntity(TeamConstants.NeutralPeasants, BuildingKind.House, spec.HelperHousePos.X, spec.HelperHousePos.Z, spec.Rotation + 0.4f, true);
                    helperHouse.EnterpriseId = ent.Id;
                    ent.BuildingIds.Add(helperHouse.Id);
                }

                // Weather-damaged village enterprise: buildings start visibly cracked & broken (~34% HP) waiting for villagers to repair!
                if (spec.TaskKind == "repair")
                {
                    mainB.IsStormDamaged = true;
                    mainB.Hp = MathF.Round(mainB.MaxHp * 0.34f);
                    if (helperHouse != null)
                    {
                        helperHouse.IsStormDamaged = true;
                        helperHouse.Hp = MathF.Round(helperHouse.MaxHp * 0.34f);
                    }
                }

                bool isWolfTerror = spec.TaskKind == "hunt" && !spec.ThreatsAreBandits;
                bool isBanditCaptive = spec.TaskKind == "hunt" && spec.ThreatsAreBandits;
                BuildingEntity shelterBldg = helperHouse ?? mainB;

                for (int p = 0; p < spec.PeasantSpawns.Count; p++)
                {
                    var pp = spec.PeasantSpawns[p];
                    var pe = SpawnUnitEntity(TeamConstants.NeutralPeasants, UnitKind.PeacefulPeasant, pp.X, pp.Z, pp.Rotation);
                    pe.HasHomePos = true;
                    pe.HomePos = new Vec2(pp.X, pp.Z);
                    pe.HomeEnterpriseId = ent.Id;
                    if (isWolfTerror)
                    {
                        // Terrorized by wolves: villagers lock themselves safely INSIDE their village house until the pack is slain!
                        pe.GarrisonedInId = shelterBldg.Id;
                        shelterBldg.GarrisonedUnitIds.Add(pe.Id);
                    }
                    else if (isBanditCaptive)
                    {
                        // Captured by bandits: visibly tied with rope to wooden stakes until bandits are defeated!
                        pe.IsCaptiveTied = true;
                    }
                    ent.PeasantUnitIds.Add(pe.Id);
                }

                for (int d = 0; d < spec.DeerSpawns.Count; d++)
                {
                    var dp = spec.DeerSpawns[d];
                    var deer = new AnimalEntity
                    {
                        Id = _nextId++,
                        Kind = NatureKind.Deer,
                        Team = -1,
                        X = dp.X,
                        Y = Map.SampleHeight(dp.X, dp.Z),
                        Z = dp.Z,
                        Rotation = (d * 2.1f) % (MathF.PI * 2f),
                        Hp = 45f,
                        MaxHp = 45f,
                        FoodRemaining = 280f,
                        Radius = 0.55f,
                        IsHostile = false,
                        IsSacred = false,
                        HomePos = dp,
                        WanderTimer = 2.5f + _rng.NextFloat() * 4.5f,
                    };
                    Animals.Add(deer);
                    _animalById[deer.Id] = deer;
                }

                if (spec.TaskKind == "hunt")
                {
                    if (spec.ThreatsAreBandits)
                    {
                        float bRad = GameData.GetUnit(UnitKind.BanditRaider).Radius;
                        for (int b = 0; b < 2; b++)
                        {
                            float ang = b * MathF.PI + 0.35f;
                            float candX = Math.Clamp(spec.ThreatCenter.X + MathF.Cos(ang) * 2.2f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            float candZ = Math.Clamp(spec.ThreatCenter.Z + MathF.Sin(ang) * 2.2f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            TryFindClearNonBuildingSpot(candX, candZ, bRad, 1.8f, out float bx, out float bz);
                            var bandit = SpawnUnitEntity(TeamConstants.NeutralShumon, UnitKind.BanditRaider, bx, bz, MathF.Atan2(spec.Center.X - bx, spec.Center.Z - bz));
                            bandit.Stance = Stance.Defensive;
                            bandit.GuardPos = spec.ThreatCenter;
                            bandit.HasGuardPos = true;
                            bandit.ShumonLastX = bx; bandit.ShumonLastZ = bz;
                            ent.ThreatUnitIds.Add(bandit.Id);
                        }
                    }
                    else
                    {
                        for (int w = 0; w < 3; w++)
                        {
                            float ang = (w / 3f) * MathF.PI * 2f + 0.25f;
                            float wx = Math.Clamp(spec.ThreatCenter.X + MathF.Cos(ang) * 2.3f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            float wz = Math.Clamp(spec.ThreatCenter.Z + MathF.Sin(ang) * 2.3f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            bool tooCloseBase = false;
                            for (int tb = 0; tb < Map.PlayerBases.Length; tb++)
                                if (Map.HasPlayerBase[tb] && Hypot(Map.PlayerBases[tb].X - wx, Map.PlayerBases[tb].Z - wz) < 28f)
                                { tooCloseBase = true; break; }
                            if (tooCloseBase || Map.IsWater(wx, wz))
                            {
                                wx = spec.ThreatCenter.X;
                                wz = spec.ThreatCenter.Z;
                            }
                            var wolf = new AnimalEntity
                            {
                                Id = _nextId++,
                                Kind = NatureKind.Wolf,
                                Team = -1,
                                X = wx,
                                Y = Map.SampleHeight(wx, wz),
                                Z = wz,
                                Rotation = MathF.Atan2(spec.Center.X - wx, spec.Center.Z - wz),
                                Hp = 105f,
                                MaxHp = 105f,
                                FoodRemaining = 160f,
                                Radius = 0.78f,
                                IsHostile = true,
                                IsSacred = false,
                                IsMythic = false,
                                AttackDamage = 14f,
                                AttackRange = 1.65f,
                                HomePos = spec.ThreatCenter,
                            };
                            Animals.Add(wolf);
                            _animalById[wolf.Id] = wolf;
                            ent.ThreatAnimalIds.Add(wolf.Id);
                        }
                    }
                    ent.ThreatsAlive = ent.ThreatAnimalIds.Count + ent.ThreatUnitIds.Count;
                }

                // Compute REAL enterprise work spots so allied villagers mine the actual gold vein,
                // chop an actual timber tree, or hoe an actual rice/pasture plot instead of whacking the building wall!
                ConfigureEnterpriseWorkSpots(ent, spec, mainB, helperHouse);

                Enterprises.Add(ent);
                _enterpriseById[ent.Id] = ent;
            }
        }

        private void ConfigureEnterpriseWorkSpots(NeutralEnterpriseEntity ent, EnterpriseSiteSpawn spec, BuildingEntity mainB, BuildingEntity? helperHouse)
        {
            Vec2 facePos = new Vec2(mainB.X + mainB.Radius + 2.2f, mainB.Z);
            float standDistFromFace = 1.65f;

            if (ent.Kind == EnterpriseKind.GoldMine)
            {
                if (spec.HasWorkFace)
                {
                    facePos = spec.WorkFacePos;
                }
                else
                {
                    ResourceNode? nearGold = null;
                    float bestD = 14.0f;
                    for (int r = 0; r < Resources.Count; r++)
                    {
                        var rn = Resources[r];
                        if (rn.Depleted || rn.Kind != NatureKind.GoldMine) continue;
                        float d = Hypot(rn.X - mainB.X, rn.Z - mainB.Z);
                        if (d < bestD) { bestD = d; nearGold = rn; }
                    }
                    if (nearGold != null)
                    {
                        facePos = new Vec2(nearGold.X, nearGold.Z);
                    }
                    else
                    {
                        float gx = Math.Clamp(mainB.X + mainB.Radius + 2.6f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                        float gz = Math.Clamp(mainB.Z + 0.6f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                        var vein = new ResourceNode
                        {
                            Id = _nextId++, Kind = NatureKind.GoldMine, ResourceKind = ResourceKind.Gold,
                            X = gx, Y = Map.SampleHeight(gx, gz), Z = gz, Rotation = 0.4f, Scale = 1.0f,
                            Amount = 800f, MaxAmount = 800f, Radius = 1.55f, Depleted = false,
                        };
                        Resources.Add(vein);
                        _resourceById[vein.Id] = vein;
                        facePos = new Vec2(gx, gz);
                    }
                }
                standDistFromFace = 2.05f;
            }
            else if (ent.Kind == EnterpriseKind.Sawmill)
            {
                ResourceNode? nearTree = null;
                float bestD = 6.2f;
                for (int r = 0; r < Resources.Count; r++)
                {
                    var rn = Resources[r];
                    if (rn.Depleted || !IsTreeKind(rn.Kind)) continue;
                    float d = Hypot(rn.X - mainB.X, rn.Z - mainB.Z);
                    if (d >= mainB.Radius + 1.1f && d < bestD) { bestD = d; nearTree = rn; }
                }
                if (nearTree != null)
                {
                    facePos = new Vec2(nearTree.X, nearTree.Z);
                }
                else
                {
                    // Place a dedicated timber-yard cedar right beside the sawmill on the open +X side
                    float tx = mainB.X + mainB.Radius + 2.3f;
                    float tz = mainB.Z + 0.25f;
                    for (int a = 0; a < 8; a++)
                    {
                        float ang = a * (MathF.PI * 0.25f);
                        float cx = Math.Clamp(mainB.X + MathF.Cos(ang) * (mainB.Radius + 2.35f), -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                        float cz = Math.Clamp(mainB.Z + MathF.Sin(ang) * (mainB.Radius + 2.35f), -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                        if (Map.IsWater(cx, cz)) continue;
                        if (helperHouse != null && Hypot(cx - helperHouse.X, cz - helperHouse.Z) < helperHouse.Radius + 2.0f) continue;
                        tx = cx; tz = cz;
                        break;
                    }
                    var timber = new ResourceNode
                    {
                        Id = _nextId++, Kind = NatureKind.TreePine, ResourceKind = ResourceKind.Wood,
                        X = tx, Y = Map.SampleHeight(tx, tz), Z = tz, Rotation = (ent.Id * 1.1f) % (MathF.PI * 2f), Scale = 1.15f,
                        Amount = 220f, MaxAmount = 220f, Radius = 0.85f, Depleted = false,
                    };
                    Resources.Add(timber);
                    _resourceById[timber.Id] = timber;
                    facePos = new Vec2(tx, tz);
                }
                standDistFromFace = 1.50f;
            }
            else // Pasture -> real neutral rice/pasture plot right next to granary
            {
                float fx = mainB.X + mainB.Radius + 2.4f;
                float fz = mainB.Z;
                for (int a = 0; a < 8; a++)
                {
                    float ang = a * (MathF.PI * 0.25f);
                    float cx = Math.Clamp(mainB.X + MathF.Cos(ang) * (mainB.Radius + 2.5f), -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                    float cz = Math.Clamp(mainB.Z + MathF.Sin(ang) * (mainB.Radius + 2.5f), -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                    if (Map.IsWater(cx, cz)) continue;
                    if (helperHouse != null && Hypot(cx - helperHouse.X, cz - helperHouse.Z) < helperHouse.Radius + 2.6f) continue;
                    fx = cx; fz = cz;
                    break;
                }
                var plot = SpawnBuildingEntity(TeamConstants.NeutralPeasants, BuildingKind.Farm, fx, fz, mainB.Rotation, true);
                plot.FoodRemaining = 500f;
                plot.MaxFood = 500f;
                plot.EnterpriseId = -1; // Visual/ambient plot only — not part of repair-damage quest count!
                facePos = new Vec2(fx, fz);
                standDistFromFace = 1.05f;
            }

            // Compute two comfortable side-by-side worker slots facing WorkFacePos (clear of solid buildings)
            float toMainX = mainB.X - facePos.X;
            float toMainZ = mainB.Z - facePos.Z;
            float toMainLen = Hypot(toMainX, toMainZ);
            float inX = toMainLen > 0.1f ? toMainX / toMainLen : -1f;
            float inZ = toMainLen > 0.1f ? toMainZ / toMainLen : 0f;
            float tanX = -inZ, tanZ = inX;

            Vec2 PickSlot(float sideSign)
            {
                float sx = Math.Clamp(facePos.X + inX * standDistFromFace + tanX * (0.68f * sideSign), -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                float sz = Math.Clamp(facePos.Z + inZ * standDistFromFace + tanZ * (0.68f * sideSign), -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                // Push clear of main building if standing slightly too close
                float dMain = Hypot(sx - mainB.X, sz - mainB.Z);
                float minMain = mainB.Radius + 0.72f;
                if (dMain < minMain && dMain > 0.05f)
                {
                    sx = mainB.X + ((sx - mainB.X) / dMain) * minMain;
                    sz = mainB.Z + ((sz - mainB.Z) / dMain) * minMain;
                }
                return new Vec2(sx, sz);
            }

            ent.WorkFacePos = facePos;
            ent.WorkSlot0 = PickSlot(1f);
            ent.WorkSlot1 = PickSlot(-1f);
            ent.HasWorkSpots = true;
        }

        private void NotifyEnterpriseThreatKilled(int entityId, bool isAnimal, int killerTeam)
        {
            if (!TeamConstants.IsPlayableTeam(killerTeam)) return;
            for (int i = 0; i < Enterprises.Count; i++)
            {
                var ent = Enterprises[i];
                if (ent.Status == 2 || ent.Status == 3 || ent.TaskKind != "hunt") continue;
                var list = isAnimal ? ent.ThreatAnimalIds : ent.ThreatUnitIds;
                for (int k = 0; k < list.Count; k++)
                {
                    if (list[k] == entityId)
                    {
                        ent.LastAttackerTeam = killerTeam;
                        return;
                    }
                }
            }
        }

        private int CountEnterpriseThreatsAlive(NeutralEnterpriseEntity ent)
        {
            int alive = 0;
            for (int k = 0; k < ent.ThreatAnimalIds.Count; k++)
                if (_animalById.TryGetValue(ent.ThreatAnimalIds[k], out var a) && !a.Dead && a.Hp > 0f) alive++;
            for (int k = 0; k < ent.ThreatUnitIds.Count; k++)
                if (_unitById.TryGetValue(ent.ThreatUnitIds[k], out var u) && u.Hp > 0f) alive++;
            ent.ThreatsAlive = alive;
            return alive;
        }

        private void OnNeutralStormBuildingRepaired(BuildingEntity repairedBldg, int helperTeam)
        {
            if (!TeamConstants.IsPlayableTeam(helperTeam)) return;

            // 1. Check Neutral Enterprise repair quest
            if (repairedBldg.EnterpriseId > 0 && _enterpriseById.TryGetValue(repairedBldg.EnterpriseId, out var ent) &&
                ent.TaskKind == "repair" && ent.Status != 2 && ent.Status != 3)
            {
                bool anyRemaining = false;
                for (int i = 0; i < ent.BuildingIds.Count; i++)
                {
                    if (_buildingById.TryGetValue(ent.BuildingIds[i], out var eb) && eb.Hp > 0f && eb.IsStormDamaged)
                    {
                        anyRemaining = true;
                        break;
                    }
                }
                if (!anyRemaining)
                    CompleteEnterprise(ent, helperTeam);
                return;
            }

            // 2. Check Storm-Damaged Peasant Hamlet quest
            for (int qi = 0; qi < _peasantQuests.Count; qi++)
            {
                var q = _peasantQuests[qi];
                if (q.Status != 1 || !q.BuildingIds.Contains(repairedBldg.Id)) continue;
                bool anyRemaining = false;
                for (int bi = 0; bi < q.BuildingIds.Count; bi++)
                {
                    if (_buildingById.TryGetValue(q.BuildingIds[bi], out var hb) && hb.Hp > 0f && hb.IsStormDamaged)
                    {
                        anyRemaining = true;
                        break;
                    }
                }
                if (!anyRemaining)
                {
                    q.Status = 2;
                    q.AcceptedByTeam = helperTeam;
                    q.RewardGranted = true;
                    q.GrantedReward = new Resources(75f, 75f, 55f, 0f);
                    var pl = Players[helperTeam];
                    pl.Resources.Wood += 75f;
                    pl.Resources.Food += 75f;
                    pl.Resources.Gold += 55f;
                    AdjustAlignment(helperTeam, 25f, $"Починка деревни {q.SettlementName} (+25 Кицунэ)");
                    EmitEvent(SimEventType.QuestCompleted, helperTeam, q.X, Map.SampleHeight(q.X, q.Z) + 1.4f, q.Z, q.Id, $"repair_hamlet:{q.SettlementName}");
                    EmitEvent(SimEventType.ToastNotice, helperTeam, q.X, Map.SampleHeight(q.X, q.Z) + 1.5f, q.Z, q.Id,
                        $"Жители «{q.SettlementName}» благодарят за починку! +75 дерева, +75 риса, +55 золота, +25 Кицунэ");
                }
                break;
            }
        }

        private void CompleteEnterprise(NeutralEnterpriseEntity ent, int helperTeam)
        {
            if (!TeamConstants.IsPlayableTeam(helperTeam)) helperTeam = 0;
            ent.Status = 2;
            ent.AlliedTeam = helperTeam;
            ent.ResourceRemaining = NeutralEnterpriseEntity.DefaultEnterpriseReserve;
            ent.MaxResource = NeutralEnterpriseEntity.DefaultEnterpriseReserve;
            ent.ThreatsAlive = 0;

            // Release any villagers who were hiding inside houses from wolves OR tied to stakes by bandits!
            for (int p = 0; p < ent.PeasantUnitIds.Count; p++)
            {
                if (_unitById.TryGetValue(ent.PeasantUnitIds[p], out var pe) && pe.Hp > 0f)
                {
                    pe.IsCaptiveTied = false;
                    if (pe.GarrisonedInId >= 0)
                    {
                        if (_buildingById.TryGetValue(pe.GarrisonedInId, out var shelter))
                            shelter.GarrisonedUnitIds.Remove(pe.Id);
                        pe.GarrisonedInId = -1;
                        float ang = p * 2.1f + 0.4f;
                        float ex = Math.Clamp(ent.X + MathF.Cos(ang) * 4.1f, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                        float ez = Math.Clamp(ent.Z + MathF.Sin(ang) * 4.1f, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                        pe.X = ex; pe.Z = ez; pe.Y = Map.SampleHeight(ex, ez);
                        pe.HomePos = new Vec2(ex, ez);
                    }
                }
            }
            for (int bi = 0; bi < ent.BuildingIds.Count; bi++)
            {
                if (_buildingById.TryGetValue(ent.BuildingIds[bi], out var eb) && eb.Hp > 0f)
                {
                    eb.IsStormDamaged = false;
                    if (eb.Hp < eb.MaxHp) eb.Hp = eb.MaxHp;
                }
            }

            string bonusNote = "";
            if (ent.TaskKind == "repair")
            {
                var pl = Players[helperTeam];
                var reward = new Resources(75f, 75f, 60f, 0f);
                pl.Resources.Wood += reward.Wood;
                pl.Resources.Food += reward.Food;
                pl.Resources.Gold += reward.Gold;
                pl.Resources.Stone += reward.Stone;
                ent.RewardGranted = true;
                ent.GrantedReward = reward;
                bonusNote = " Награда за ремонт: +75 дерева, +75 риса, +60 золота.";
            }

            AdjustAlignment(helperTeam, 35f, $"Помощь предприятию: {ent.Name} (+35 Кицунэ)");
            EmitEvent(SimEventType.QuestCompleted, helperTeam, ent.X, Map.SampleHeight(ent.X, ent.Z) + 1.4f, ent.Z, ent.Id, $"enterprise:{ent.Name}");
            ClearDialogsForEnterprise(ent.Id, helperTeam);

            int maxResDisplay = (int)MathF.Round(ent.MaxResource);
            string yieldDesc = ent.Kind switch
            {
                EnterpriseKind.Sawmill => "древесины (+35% скорости)",
                EnterpriseKind.GoldMine => "золота (+35% скорости)",
                _ => "провизии (+35% скорости)",
            };
            SetTeamDialog(helperTeam, new QuestDialogPrompt
            {
                Id = _nextDialogId++,
                Team = helperTeam,
                Speaker = ent.Name,
                Title = $"Союз с предприятием! · {ent.Name}",
                Text = $"Благодарим за помощь!{bonusNote} Направляйте крестьян прямо на наше предприятие (макс. 2 крестьянина одновременно) — доступно {maxResDisplay} ед. {yieldDesc} с автоматической сдачей в казну клана!",
                QuestKind = "enterprise",
                HasTargetPos = true,
                TargetPos = new Vec2(ent.X, ent.Z),
                QuestId = ent.Id,
                PeasantQuestId = ent.Id,
                DeclineLabel = "Отлично",
            }, 10.0f);
        }

        public bool AcceptQuest(int team, int questId)
        {
            if (!TeamConstants.IsPlayableTeam(team) || Players[team].Defeated) return false;
            if (!_enterpriseById.TryGetValue(questId, out var ent)) return false;
            ent.DiscoveredByTeam[team] = true;
            if (ent.Status == 2 || ent.Status == 3) return false;
            if (!_buildingById.TryGetValue(ent.MainBuildingId, out var mb) || mb.Hp <= 0f)
            {
                ent.Status = 3;
                ClearDialogsForEnterprise(ent.Id);
                return false;
            }

            if (ent.TaskKind == "repair")
            {
                ent.Status = 1;
                if (ent.AcceptedByTeam < 0) ent.AcceptedByTeam = team;
                Fog.RevealAreaForTeam(team, ent.X, ent.Z, 11f);
                SetTeamDialog(team, new QuestDialogPrompt
                {
                    Id = _nextDialogId++,
                    Team = team,
                    Speaker = ent.Name,
                    Title = $"Задание принято · Ремонт {ent.Name}",
                    Text = "Выделите своих крестьян и нажмите ПКМ по потрескавшимся зданиям предприятия, чтобы починить их и получить награду!",
                    QuestKind = "enterprise",
                    HasTargetPos = true,
                    TargetPos = new Vec2(ent.X, ent.Z),
                    QuestId = ent.Id,
                    PeasantQuestId = ent.Id,
                    DeclineLabel = "Послать крестьян",
                }, 8.0f);
                EmitEvent(SimEventType.QuestAccepted, team, ent.X, Map.SampleHeight(ent.X, ent.Z) + 1.0f, ent.Z, ent.Id, $"enterprise_repair:{ent.Name}");
                return true;
            }

            if (ent.TaskKind == "donate")
            {
                if (ent.Status != 0) return false;
                var cost = new Resources(ent.ReqWood, ent.ReqFood, ent.ReqGold, ent.ReqStone);
                if (Config.Mode != GameMode.Training)
                {
                    if (!Players[team].Resources.CanAfford(cost)) return false;
                    Players[team].Resources.Deduct(cost);
                }
                ent.AcceptedByTeam = team;
                CompleteEnterprise(ent, team);
                return true;
            }

            // "hunt" task
            int alive = CountEnterpriseThreatsAlive(ent);
            if (alive == 0)
            {
                CompleteEnterprise(ent, team);
                return true;
            }
            if (ent.Status == 0 || (ent.Status == 1 && ent.AcceptedByTeam != team))
            {
                ent.Status = 1;
                if (ent.AcceptedByTeam < 0) ent.AcceptedByTeam = team;
                Fog.RevealAreaForTeam(team, ent.ThreatCenter.X, ent.ThreatCenter.Z, 11f);
                SetTeamDialog(team, new QuestDialogPrompt
                {
                    Id = _nextDialogId++,
                    Team = team,
                    Speaker = ent.Name,
                    Title = $"Задание принято · {ent.Name}",
                    Text = $"Угроза отмечена на карте (осталось противников: {alive}). Уничтожьте их, чтобы получить союзный доступ к предприятию (+35% добычи)!",
                    QuestKind = "enterprise",
                    HasTargetPos = true,
                    TargetPos = ent.ThreatCenter,
                    QuestId = ent.Id,
                    PeasantQuestId = ent.Id,
                    DeclineLabel = "В путь",
                }, 8.0f);
                EmitEvent(SimEventType.QuestAccepted, team, ent.ThreatCenter.X, Map.SampleHeight(ent.ThreatCenter.X, ent.ThreatCenter.Z) + 1.0f, ent.ThreatCenter.Z, ent.Id, $"enterprise:{ent.Name}");
                return true;
            }
            return false;
        }

        private void TickNeutralEnterprises(float stepDt)
        {
            for (int i = 0; i < Enterprises.Count; i++)
            {
                var ent = Enterprises[i];
                for (int t = 0; t < TeamConstants.MaxPlayableTeams; t++)
                    if (ent.DeclineCooldownByTeam[t] > 0f)
                        ent.DeclineCooldownByTeam[t] = MathF.Max(0f, ent.DeclineCooldownByTeam[t] - stepDt);

                if (ent.Status == 2 || ent.Status == 3) continue;

                // Main building destroyed -> enterprise fails
                if (!_buildingById.TryGetValue(ent.MainBuildingId, out var mb) || mb.Hp <= 0f)
                {
                    ent.Status = 3;
                    ClearDialogsForEnterprise(ent.Id);
                    continue;
                }

                // Safety guard for repair-task enterprises: never report ThreatsAlive > 0 or stay stuck after full HP repair!
                if (ent.TaskKind == "repair")
                {
                    ent.ThreatsAlive = 0;
                    bool anyNeedsRepair = false;
                    int repairerTeam = TeamConstants.IsPlayableTeam(ent.AcceptedByTeam) ? ent.AcceptedByTeam : -1;
                    for (int bi = 0; bi < ent.BuildingIds.Count; bi++)
                    {
                        if (_buildingById.TryGetValue(ent.BuildingIds[bi], out var eb) && eb.Hp > 0f)
                        {
                            if (eb.Hp >= eb.MaxHp - 0.5f && eb.IsStormDamaged)
                                eb.IsStormDamaged = false;
                            if (TeamConstants.IsPlayableTeam(eb.LastRepairerTeam))
                                repairerTeam = eb.LastRepairerTeam;
                            if (eb.IsStormDamaged || eb.Hp < eb.MaxHp - 0.5f)
                                anyNeedsRepair = true;
                        }
                    }
                    if (!anyNeedsRepair)
                    {
                        CompleteEnterprise(ent, repairerTeam >= 0 ? repairerTeam : 0);
                        continue;
                    }
                }

                // Hunt completion check (works whether accepted beforehand OR threats slain directly!)
                if (ent.TaskKind == "hunt" && (ent.ThreatAnimalIds.Count + ent.ThreatUnitIds.Count) > 0)
                {
                    int alive = CountEnterpriseThreatsAlive(ent);
                    if (alive == 0)
                    {
                        int helperTeam = TeamConstants.IsPlayableTeam(ent.LastAttackerTeam) ? ent.LastAttackerTeam
                            : TeamConstants.IsPlayableTeam(ent.AcceptedByTeam) ? ent.AcceptedByTeam : -1;
                        if (helperTeam < 0)
                        {
                            float bestD = 30f;
                            for (int ui = 0; ui < Units.Count; ui++)
                            {
                                var u = Units[ui];
                                if (!TeamConstants.IsPlayableTeam(u.Team) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                                float d = MathF.Min(Hypot(u.X - ent.ThreatCenter.X, u.Z - ent.ThreatCenter.Z), Hypot(u.X - ent.X, u.Z - ent.Z));
                                if (d < bestD) { bestD = d; helperTeam = u.Team; }
                            }
                        }
                        CompleteEnterprise(ent, helperTeam >= 0 ? helperTeam : 0);
                        continue;
                    }
                }

                // Approach dialog trigger (strictly per-team!)
                if (ent.Status == 0)
                {
                    for (int ui = 0; ui < Units.Count; ui++)
                    {
                        var u = Units[ui];
                        if (!TeamConstants.IsPlayableTeam(u.Team) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                        if (Players[u.Team].Defeated) continue;
                        if (_teamDialogs[u.Team] != null || ent.DeclineCooldownByTeam[u.Team] > 0f) continue;
                        if (u.Order.Kind == OrderKind.AttackUnit || u.Order.Kind == OrderKind.AttackBuilding) continue;
                        if (Hypot(u.X - ent.X, u.Z - ent.Z) > 11.5f) continue;

                        bool isHunt = ent.TaskKind == "hunt";
                        bool isRepair = ent.TaskKind == "repair";
                        bool canAccept = isHunt || isRepair || Config.Mode == GameMode.Training ||
                            Players[u.Team].Resources.CanAfford(new Resources(ent.ReqWood, ent.ReqFood, ent.ReqGold, ent.ReqStone));
                        string acceptLabel;
                        if (isHunt)
                        {
                            acceptLabel = "Принять задание (уничтожить угрозу)";
                        }
                        else if (isRepair)
                        {
                            acceptLabel = "Принять задание (починить здания крестьянами)";
                        }
                        else if (ent.ReqWood > 0)
                        {
                            acceptLabel = $"Помочь (отдать {ent.ReqWood} дерева)";
                        }
                        else if (ent.ReqFood > 0)
                        {
                            acceptLabel = $"Помочь (отдать {ent.ReqFood} риса)";
                        }
                        else if (ent.ReqStone > 0)
                        {
                            acceptLabel = $"Помочь (отдать {ent.ReqStone} камня)";
                        }
                        else
                        {
                            acceptLabel = $"Помочь (отдать {ent.ReqGold} золота)";
                        }

                        int offerRes = (int)MathF.Round(ent.MaxResource);
                        string resRewardText = ent.Kind switch
                        {
                            EnterpriseKind.Sawmill => $"лесопилку (макс. 2 крестьянина, +35% добычи дерева, {offerRes} ед., автосдача)",
                            EnterpriseKind.GoldMine => $"золотую шахту (макс. 2 крестьянина, +35% добычи золота, {offerRes} ед., автосдача)",
                            _ => $"пастбище (макс. 2 крестьянина, +35% добычи провизии, {offerRes} ед., автосдача)",
                        };

                        SetTeamDialog(u.Team, new QuestDialogPrompt
                        {
                            Id = _nextDialogId++,
                            Team = u.Team,
                            Speaker = $"Староста · {ent.Name}",
                            Title = ent.Name,
                            Text = $"{ent.Description}\n\nНаграда: союзный доступ к {resRewardText} (+35 Кицунэ).",
                            QuestKind = "enterprise",
                            HasTargetPos = true,
                            TargetPos = isHunt ? ent.ThreatCenter : new Vec2(ent.X, ent.Z),
                            QuestId = ent.Id,
                            PeasantQuestId = ent.Id,
                            AcceptLabel = acceptLabel,
                            CanAccept = canAccept,
                            DeclineLabel = "Позже",
                        }, 0f);
                    }
                }
            }
        }

        private UnitEntity? FindPlayableUnitNear(float x, float z, float radius)
        {
            float rSq = radius * radius;
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (!TeamConstants.IsPlayableTeam(u.Team) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                if (Players[u.Team].Defeated) continue;
                float dx = u.X - x;
                float dz = u.Z - z;
                if (dx * dx + dz * dz <= rSq) return u;
            }
            return null;
        }

        private bool HasTeamDiscoveredPoint(int team, float qx, float qz)
        {
            if (!TeamConstants.IsPlayableTeam(team) || Players[team].Defeated) return false;
            if (!Fog.IsRevealMap && Fog.IsExplored(team, qx, qz)) return true;

            _spatial.QueryRadius(qx, qz, 22.0f, Units, _spatialScratch);
            int uCount = Units.Count;
            for (int k = 0; k < _spatialScratch.Count; k++)
            {
                int idx = _spatialScratch[k];
                if ((uint)idx >= (uint)uCount) continue;
                var u = Units[idx];
                if (u.Team == team && u.Hp > 0f && u.GarrisonedInId < 0)
                    return true;
            }
            for (int bi = 0; bi < Buildings.Count; bi++)
            {
                var b = Buildings[bi];
                if (b.Team == team && b.Hp > 0f && Hypot(b.X - qx, b.Z - qz) <= 22.0f)
                    return true;
            }
            return false;
        }

        private void TryDiscoverQuestForTeam(bool[] discoveredByTeam, int team, float qx, float qz, int entityId, string title)
        {
            if ((uint)team >= (uint)discoveredByTeam.Length || discoveredByTeam[team]) return;
            if (!HasTeamDiscoveredPoint(team, qx, qz)) return;
            discoveredByTeam[team] = true;
            if (_humanTeams.Contains(team))
            {
                EmitEvent(SimEventType.ToastNotice, team, qx, Map.SampleHeight(qx, qz) + 1.5f, qz, entityId,
                    $"Новое задание: {title}!");
            }
        }

        private void UpdateQuestDiscovery()
        {
            var sq = _samuraiQuest;
            var eq = _edoiaQuest;
            for (int ti = 0; ti < _activeTeams.Length; ti++)
            {
                int t = _activeTeams[ti];
                if (!TeamConstants.IsPlayableTeam(t) || Players[t].Defeated) continue;

                if (sq.Phase != SamuraiQuestPhase.Completed && sq.Phase != SamuraiQuestPhase.Failed)
                {
                    if (sq.AcceptedByTeam == t) sq.DiscoveredByTeam[t] = true;
                    TryDiscoverQuestForTeam(sq.DiscoveredByTeam, t, sq.HousePos.X, sq.HousePos.Z, sq.SamuraiUnitId, "Пленница разбойников");
                }
                if (eq.Phase != EdoiaQuestPhase.Completed)
                {
                    if (eq.AcceptedByTeam == t) eq.DiscoveredByTeam[t] = true;
                    TryDiscoverQuestForTeam(eq.DiscoveredByTeam, t, eq.EdoiaCenter.X, eq.EdoiaCenter.Z, -1, "Племя Эдуя и Шумоны");
                }
                for (int i = 0; i < Enterprises.Count; i++)
                {
                    var ent = Enterprises[i];
                    if (ent.Status == 3) continue;
                    if (ent.AcceptedByTeam == t || ent.AlliedTeam == t) ent.DiscoveredByTeam[t] = true;
                    TryDiscoverQuestForTeam(ent.DiscoveredByTeam, t, ent.X, ent.Z, ent.Id, ent.Name);
                }
                for (int i = 0; i < _peasantQuests.Count; i++)
                {
                    var pq = _peasantQuests[i];
                    if (pq.Status != 1) continue;
                    if (pq.AcceptedByTeam == t) pq.DiscoveredByTeam[t] = true;
                    TryDiscoverQuestForTeam(pq.DiscoveredByTeam, t, pq.X, pq.Z, pq.Id, pq.Title);
                }
            }
        }

        private void UpdateQuests(float dt)
        {
            _questAccum += dt;
            if (_questAccum < 0.2499f) return;
            _questAccum = 0f;

            UpdateQuestDiscovery();

            // =========================================================================
            // QUEST 1: SAMURAI'S CAPTIVE WIFE
            // =========================================================================
            var sq = _samuraiQuest;
            UnitEntity? samurai = _unitById.TryGetValue(sq.SamuraiUnitId, out var samU) && samU.Hp > 0f ? samU : null;
            UnitEntity? wife = _unitById.TryGetValue(sq.WifeUnitId, out var wifeU) && wifeU.Hp > 0f ? wifeU : null;

            int aliveBandits = 0;
            for (int i = 0; i < sq.BanditIds.Count; i++)
                if (_unitById.TryGetValue(sq.BanditIds[i], out var bu) && bu.Hp > 0f) aliveBandits++;
            sq.BanditsAlive = aliveBandits;

            if (sq.Phase == SamuraiQuestPhase.Inactive && samurai != null)
            {
                var visitor = FindPlayableUnitNear(samurai.X, samurai.Z, 10.5f);
                if (visitor != null)
                {
                    sq.Phase = SamuraiQuestPhase.Active;
                    sq.AcceptedByTeam = visitor.Team;
                    Fog.RevealAreaForTeam(visitor.Team, sq.CampPos.X, sq.CampPos.Z, 13f);
                    SetTeamDialog(visitor.Team, new QuestDialogPrompt
                    {
                        Id = _nextDialogId++,
                        Team = visitor.Team,
                        Speaker = "Самурай-хозяин усадьбы",
                        Title = "Квест: Пленница разбойников",
                        Text = "Остановись, благородный воин! Разбойники напали на мой дом и увели мою жену в своё логово! Я отметил место на карте. Перебей бандитов и приведи её ко мне живой — я щедро отблагодарю тебя!",
                        QuestKind = "samurai",
                        HasTargetPos = true,
                        TargetPos = sq.CampPos,
                        DeclineLabel = "Понятно",
                    }, 14.0f);
                    EmitEvent(SimEventType.QuestAccepted, visitor.Team, sq.CampPos.X, Map.SampleHeight(sq.CampPos.X, sq.CampPos.Z) + 1.0f, sq.CampPos.Z, samurai.Id, "samurai_wife");
                }
            }
            else if ((sq.Phase == SamuraiQuestPhase.Active || sq.Phase == SamuraiQuestPhase.Rescued) && wife == null)
            {
                sq.Phase = SamuraiQuestPhase.WifeDead;
                int team = TeamConstants.IsPlayableTeam(sq.AcceptedByTeam) ? sq.AcceptedByTeam : 0;
                SetTeamDialog(team, new QuestDialogPrompt
                {
                    Id = _nextDialogId++,
                    Team = team,
                    Speaker = "Вестник битвы",
                    Title = "Жена самурая погибла!",
                    Text = "Связанная пленница погибла в бою... Будьте осторожны, если вернётесь к дому самурая с этой вестью!",
                    QuestKind = "samurai",
                    HasTargetPos = true,
                    TargetPos = sq.HousePos,
                    DeclineLabel = "Закрыть",
                }, 10.0f);
                EmitEvent(SimEventType.QuestFailed, team, sq.HousePos.X, Map.SampleHeight(sq.HousePos.X, sq.HousePos.Z) + 1.0f, sq.HousePos.Z, -1, "wife_dead");
            }
            else if (sq.Phase == SamuraiQuestPhase.WifeDead && samurai != null)
            {
                var visitor = FindPlayableUnitNear(samurai.X, samurai.Z, 10.5f);
                if (visitor != null)
                {
                    sq.Phase = SamuraiQuestPhase.Hostile;
                    samurai.Team = TeamConstants.NeutralShumon;
                    samurai.MaxHp = 560f;
                    samurai.Hp = 560f;
                    samurai.Stance = Stance.Aggressive;
                    samurai.Order = new UnitOrder
                    {
                        Kind = OrderKind.AttackUnit,
                        TargetId = visitor.Id,
                        HasTargetPos = true,
                        TargetPos = new Vec2(visitor.X, visitor.Z),
                    };
                    AssignUnitPath(samurai, visitor.X, visitor.Z, true);
                    SetTeamDialog(visitor.Team, new QuestDialogPrompt
                    {
                        Id = _nextDialogId++,
                        Team = visitor.Team,
                        Speaker = "Обезумевший Самурай",
                        Title = "Месть за жену!",
                        Text = "Ты не уберёг её!! Моя жена мертва по твоей вине! Обнажай клинок — сегодня ты заплатишь за это жизнью!",
                        QuestKind = "samurai",
                        HasTargetPos = true,
                        TargetPos = new Vec2(samurai.X, samurai.Z),
                        DeclineLabel = "В бой!",
                    }, 11.0f);
                }
            }
            else if (sq.Phase == SamuraiQuestPhase.Active && aliveBandits == 0 && wife != null)
            {
                sq.Phase = SamuraiQuestPhase.Rescued;
                wife.IsCaptiveTied = false; // Untie captive wife from wooden stake!
                if (!TeamConstants.IsPlayableTeam(sq.AcceptedByTeam))
                {
                    var rescuer = FindPlayableUnitNear(wife.X, wife.Z, 20f);
                    sq.AcceptedByTeam = rescuer != null ? rescuer.Team : 0;
                }
                int team = sq.AcceptedByTeam;
                SetTeamDialog(team, new QuestDialogPrompt
                {
                    Id = _nextDialogId++,
                    Team = team,
                    Speaker = "Жена самурая",
                    Title = "Пленница освобождена!",
                    Text = "Спасибо за спасение! Пожалуйста, проводи меня обратно к дому мужа — я буду идти прямо за твоими воинами!",
                    QuestKind = "samurai",
                    HasTargetPos = true,
                    TargetPos = sq.HousePos,
                    DeclineLabel = "В путь",
                }, 12.0f);
                EmitEvent(SimEventType.QuestUpdated, team, wife.X, wife.Y + 1.0f, wife.Z, wife.Id, "wife_rescued");
            }
            else if (sq.Phase == SamuraiQuestPhase.Rescued && wife != null)
            {
                Vec2 targetHome = samurai != null ? new Vec2(samurai.X, samurai.Z) : sq.HousePos;
                float distHome = Hypot(wife.X - targetHome.X, wife.Z - targetHome.Z);
                if (distHome <= 8.5f)
                {
                    sq.Phase = SamuraiQuestPhase.Completed;
                    int winTeam = TeamConstants.IsPlayableTeam(sq.AcceptedByTeam) ? sq.AcceptedByTeam : 0;
                    var p = Players[winTeam];
                    p.Resources.Gold += 300f;
                    p.Resources.Food += 250f;
                    p.Resources.Wood += 200f;
                    GrantHeroXpNear(winTeam, targetHome.X, targetHome.Z, 180f);
                    SetTeamDialog(winTeam, new QuestDialogPrompt
                    {
                        Id = _nextDialogId++,
                        Team = winTeam,
                        Speaker = "Самурай и его жена",
                        Title = "Квест выполнен! (+300 Золота, +250 Риса, +200 Дерева)",
                        Text = "Благодарю от всего сердца! Прими это золото и припасы. Теперь мы садимся на коня и уезжаем прочь от этой войны. Да хранят тебя ками!",
                        QuestKind = "samurai",
                        DeclineLabel = "Принять",
                    }, 12.0f);

                    float rideYaw = MathF.Atan2(targetHome.X, targetHome.Z);
                    float homeY = Map.SampleHeight(targetHome.X, targetHome.Z);
                    EmitEvent(SimEventType.QuestSamuraiDepart, winTeam, targetHome.X, homeY, targetHome.Z, samurai?.Id ?? -1,
                        rideYaw.ToString("F2", System.Globalization.CultureInfo.InvariantCulture));
                    EmitEvent(SimEventType.QuestCompleted, winTeam, targetHome.X, homeY + 1.2f, targetHome.Z, -1, "samurai_wife");
                    AdjustAlignment(winTeam, 80f, "Спасение жены самурая (+80 Кицунэ)");

                    if (samurai != null)
                    {
                        samurai.Hp = 0f;
                        samurai.DeathTimer = DeathDespawnSeconds + 1f;
                    }
                    wife.Hp = 0f;
                    wife.DeathTimer = DeathDespawnSeconds + 1f;
                }
                else if (distHome <= 16.0f)
                {
                    wife.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = targetHome, TargetId = -1 };
                    AssignUnitPath(wife, targetHome.X, targetHome.Z, false);
                }
                else
                {
                    int escortTeam = TeamConstants.IsPlayableTeam(sq.AcceptedByTeam) ? sq.AcceptedByTeam : 0;
                    UnitEntity? escort = null;
                    float bestD = 16.5f;
                    for (int i = 0; i < Units.Count; i++)
                    {
                        var u = Units[i];
                        if (u.Team != escortTeam || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                        float d = Hypot(u.X - wife.X, u.Z - wife.Z);
                        if (d < bestD) { bestD = d; escort = u; }
                    }
                    if (escort != null && bestD > 3.2f)
                    {
                        wife.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = new Vec2(escort.X, escort.Z), TargetId = -1 };
                        AssignUnitPath(wife, escort.X, escort.Z, false);
                    }
                }
            }

            // =========================================================================
            // QUEST 2: EDOIA PACIFISTS (GODDESS SUNMO) & SHUMON NOMADS
            // =========================================================================
            var eq = _edoiaQuest;
            int aliveShumonBldgs = 0;
            for (int i = 0; i < eq.ShumonBuildingIds.Count; i++)
                if (_buildingById.TryGetValue(eq.ShumonBuildingIds[i], out var sb) && sb.Hp > 0f) aliveShumonBldgs++;
            int aliveShumonUnits = 0;
            for (int i = 0; i < eq.ShumonUnitIds.Count; i++)
                if (_unitById.TryGetValue(eq.ShumonUnitIds[i], out var su) && su.Hp > 0f) aliveShumonUnits++;
            eq.ShumonRemaining = aliveShumonBldgs + aliveShumonUnits;

            if (eq.Phase == EdoiaQuestPhase.Inactive)
            {
                var visitor = FindPlayableUnitNear(eq.EdoiaCenter.X, eq.EdoiaCenter.Z, 22.5f);
                if (visitor == null)
                {
                    var exploredVisitor = FindPlayableUnitNear(eq.EdoiaCenter.X, eq.EdoiaCenter.Z, 26.0f);
                    if (exploredVisitor != null && (Fog.IsRevealMap || Fog.IsExplored(exploredVisitor.Team, eq.EdoiaCenter.X, eq.EdoiaCenter.Z)))
                        visitor = exploredVisitor;
                }
                if (visitor != null)
                {
                    eq.AcceptedByTeam = visitor.Team;
                    eq.DiscoveredByTeam[visitor.Team] = true;
                    Fog.RevealAreaForTeam(visitor.Team, eq.ShumonCenter.X, eq.ShumonCenter.Z, 16f);
                    if (eq.ShumonRemaining == 0)
                    {
                        eq.Phase = EdoiaQuestPhase.ReadyTurnIn;
                        EmitEvent(SimEventType.QuestAccepted, visitor.Team, eq.ShumonCenter.X, Map.SampleHeight(eq.ShumonCenter.X, eq.ShumonCenter.Z) + 1.0f, eq.ShumonCenter.Z, -1, "edoia_shumon");
                    }
                    else
                    {
                        eq.Phase = EdoiaQuestPhase.Active;
                        SetTeamDialog(visitor.Team, new QuestDialogPrompt
                        {
                            Id = _nextDialogId++,
                            Team = visitor.Team,
                            Speaker = "Старейшина племени Эдуя",
                            Title = "Квест: Племя Эдуя и Кочевники Шумоны",
                            Text = "Мир тебе, путник. Наше племя Эдуя — убеждённые пацифисты: богиня Суньмо даровала нашему городу нерушимый щит от любых атак, но наша вера запрещает проливать кровь. Жестокие кочевники Шумоны пользуются этим и постоянно совершают набеги на наши земли! Разгроми их стойбище и вернись к нам — мы наградим тебя ресурсами и раскроем Дар Суньмо!",
                            QuestKind = "edoia",
                            HasTargetPos = true,
                            TargetPos = eq.ShumonCenter,
                            DeclineLabel = "Помочь Эдуя",
                        }, 15.0f);
                        EmitEvent(SimEventType.QuestAccepted, visitor.Team, eq.ShumonCenter.X, Map.SampleHeight(eq.ShumonCenter.X, eq.ShumonCenter.Z) + 1.0f, eq.ShumonCenter.Z, -1, "edoia_shumon");
                    }
                }
            }

            if (eq.Phase == EdoiaQuestPhase.Active && eq.ShumonRemaining == 0)
            {
                eq.Phase = EdoiaQuestPhase.ReadyTurnIn;
                int team = TeamConstants.IsPlayableTeam(eq.AcceptedByTeam) ? eq.AcceptedByTeam : 0;
                SetTeamDialog(team, new QuestDialogPrompt
                {
                    Id = _nextDialogId++,
                    Team = team,
                    Speaker = "Старейшина племени Эдуя",
                    Title = "Шумоны разгромлены! Вернитесь к Эдуя",
                    Text = "Стойбище кочевников Шумонов уничтожено! Возвращайтесь в город Эдуя, чтобы получить богатую награду и способность «Дар Суньмо»!",
                    QuestKind = "edoia",
                    HasTargetPos = true,
                    TargetPos = eq.EdoiaCenter,
                    DeclineLabel = "К Эдуя",
                }, 13.0f);
                EmitEvent(SimEventType.QuestUpdated, team, eq.EdoiaCenter.X, Map.SampleHeight(eq.EdoiaCenter.X, eq.EdoiaCenter.Z) + 1.0f, eq.EdoiaCenter.Z, -1, "shumon_cleared");
            }

            if (eq.Phase == EdoiaQuestPhase.ReadyTurnIn)
            {
                var visitor = FindPlayableUnitNear(eq.EdoiaCenter.X, eq.EdoiaCenter.Z, 15.5f);
                if (visitor != null)
                {
                    eq.Phase = EdoiaQuestPhase.Completed;
                    int winTeam = visitor.Team;
                    var p = Players[winTeam];
                    p.Resources.Gold += 420f;
                    p.Resources.Food += 360f;
                    p.Resources.Wood += 280f;
                    p.Resources.Stone += 150f;
                    p.SunmoGiftUnlocked = true;
                    p.SunmoGiftCooldown = 0f;
                    SetTeamDialog(winTeam, new QuestDialogPrompt
                    {
                        Id = _nextDialogId++,
                        Team = winTeam,
                        Speaker = "Жрица Богини Суньмо (Эдуя)",
                        Title = "Награда Эдуя · Открыт «Дар Суньмо»!",
                        Text = "Племя Эдуя свободно! Прими +420 Золота, +360 Риса, +280 Дерева, +150 Камня и священный ДАР СУНЬМО ([U]): раз в 3 минуты ты можешь остановить ВСЕ бои на карте на 30 секунд (кроме охоты на животных)!",
                        QuestKind = "sunmo",
                        DeclineLabel = "Слава Суньмо",
                    }, 15.0f);
                    EmitEvent(SimEventType.QuestCompleted, winTeam, eq.EdoiaCenter.X, Map.SampleHeight(eq.EdoiaCenter.X, eq.EdoiaCenter.Z) + 1.6f, eq.EdoiaCenter.Z, -1, "edoia_sunmo_gift");
                    AdjustAlignment(winTeam, 100f, "Освобождение племени Эдуя (+100 Кицунэ)");
                }
            }

            // Periodic Shumon harassment riders probing Edoia's outskirts so players visibly see constant raids on Edoia!
            if (aliveShumonBldgs > 0 && ElapsedSeconds >= eq.NextEdoiaHarassTime && SunmoPeaceTimer <= 0f)
            {
                eq.NextEdoiaHarassTime = ElapsedSeconds + 150f;
                int existingShumon = 0;
                for (int ui = 0; ui < Units.Count; ui++)
                    if (Units[ui].Team == TeamConstants.NeutralShumon && Units[ui].Kind == UnitKind.ShumonRider && Units[ui].Hp > 0f) existingShumon++;
                if (existingShumon < 10)
                {
                    var harassers = new List<int>(2);
                    float rRad = GameData.GetUnit(UnitKind.ShumonRider).Radius;
                    for (int r = 0; r < 2; r++)
                    {
                        float ang = r * MathF.PI + 0.4f;
                        float candX = Math.Clamp(eq.ShumonCenter.X + MathF.Cos(ang) * 7.0f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                        float candZ = Math.Clamp(eq.ShumonCenter.Z + MathF.Sin(ang) * 7.0f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                        TryFindClearNonBuildingSpot(candX, candZ, rRad, 1.8f, out float sx, out float sz);
                        var rider = SpawnUnitEntity(TeamConstants.NeutralShumon, UnitKind.ShumonRider, sx, sz, MathF.Atan2(eq.EdoiaCenter.X - sx, eq.EdoiaCenter.Z - sz));
                        rider.Stance = Stance.Aggressive;
                        rider.ShumonLastX = sx; rider.ShumonLastZ = sz;
                        harassers.Add(rider.Id);
                    }
                    if (harassers.Count > 0)
                    {
                        float ex = Math.Clamp(eq.EdoiaCenter.X + (eq.ShumonCenter.X - eq.EdoiaCenter.X) * 0.18f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                        float ez = Math.Clamp(eq.EdoiaCenter.Z + (eq.ShumonCenter.Z - eq.EdoiaCenter.Z) * 0.18f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                        for (int hi = 0; hi < harassers.Count; hi++)
                        {
                            float stagAng = (hi / (float)Math.Max(1, harassers.Count)) * MathF.PI * 2f + 0.5f;
                            float gx = Math.Clamp(ex + MathF.Cos(stagAng) * 2.5f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                            float gz = Math.Clamp(ez + MathF.Sin(stagAng) * 2.5f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                            IssueMove(new[] { harassers[hi] }, gx, gz, true);
                        }
                    }
                }
            }

            // Shumon Nomad periodic raid waves after 10 minutes (600s) while Shumon camp stands
            if (aliveShumonBldgs > 0 && ElapsedSeconds >= eq.NextRaidTime && SunmoPeaceTimer <= 0f)
            {
                eq.NextRaidTime = ElapsedSeconds + 115f;
                int targetTeam = _activeTeams[_rng.NextInt(_activeTeams.Length)];
                if (!Players[targetTeam].Defeated)
                {
                    Vec2 targetPos = Map.HasPlayerBase[targetTeam] ? Map.PlayerBases[targetTeam] : Map.PlayerBase;
                    var raiders = new List<int>(6);
                    float rRad = GameData.GetUnit(UnitKind.ShumonRider).Radius;
                    for (int r = 0; r < 4; r++)
                    {
                        float ang = (r / 4f) * MathF.PI * 2f;
                        float candX = Math.Clamp(eq.ShumonCenter.X + MathF.Cos(ang) * 7.5f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                        float candZ = Math.Clamp(eq.ShumonCenter.Z + MathF.Sin(ang) * 7.5f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                        TryFindClearNonBuildingSpot(candX, candZ, rRad, 1.8f, out float sx, out float sz);
                        var raider = SpawnUnitEntity(TeamConstants.NeutralShumon, UnitKind.ShumonRider, sx, sz, MathF.Atan2(targetPos.X - sx, targetPos.Z - sz));
                        raider.Stance = Stance.Aggressive;
                        raider.ShumonRaidTeam = targetTeam;
                        raider.ShumonLastX = sx; raider.ShumonLastZ = sz;
                        raiders.Add(raider.Id);
                    }
                    if (raiders.Count > 0)
                    {
                        for (int ri = 0; ri < raiders.Count; ri++)
                        {
                            float stagAng = (ri / (float)Math.Max(1, raiders.Count)) * MathF.PI * 2f + 0.35f;
                            float gx = Math.Clamp(targetPos.X + MathF.Cos(stagAng) * 2.5f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                            float gz = Math.Clamp(targetPos.Z + MathF.Sin(stagAng) * 2.5f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                            IssueMove(new[] { raiders[ri] }, gx, gz, true);
                        }
                        EmitEvent(SimEventType.ShumonRaid, targetTeam, targetPos.X, Map.SampleHeight(targetPos.X, targetPos.Z) + 1.0f, targetPos.Z, -1, targetTeam.ToString());
                    }
                }
            }

            // =========================================================================
            // QUEST 3: 6 NEUTRAL PEACEFUL ENTERPRISES
            // =========================================================================
            TickNeutralEnterprises(0.25f);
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
                "Алтарь Сусаноо · 須佐之男",
                "Храм Цукуёми · 月読",
            };

            bool IsDryFootprint(float px, float pz, bool checkWalkable)
            {
                if (MathF.Abs(px) > MapData.MapHalf - 8f || MathF.Abs(pz) > MapData.MapHalf - 8f) return false;
                if (Map.IsWater(px, pz) || Map.IsOnBridge(px, pz, 1.5f)) return false;
                if (Map.SampleRawTerrainHeight(px, pz) < Map.WaterY + 0.18f) return false;
                if (checkWalkable && (Map.SampleNormal(px, pz).Y < 0.72f || !Nav.IsWorldWalkable(px, pz))) return false;
                return true;
            }

            bool IsSpotClearForSacredSite(float x, float z, float minBldgDist)
            {
                if (MathF.Abs(x) > MapData.MapHalf - 16f || MathF.Abs(z) > MapData.MapHalf - 16f) return false;
                if (Map.IsWater(x, z) || Map.IsOnBridge(x, z, 2.5f) || Map.SampleRawTerrainHeight(x, z) < Map.WaterY + 0.22f ||
                    Map.SampleNormal(x, z).Y < 0.80f || !Nav.IsWorldWalkable(x, z)) return false;

                // Inner ring (4.5m: Torii pillars, banners & fox statues) must be 100% dry & walkable;
                // Outer ring (9.0m: full 7.5m golden capture aura + shore margin) must be 100% dry & bridge-free!
                for (int s = 0; s < 8; s++)
                {
                    float a = (s / 8f) * MathF.PI * 2f;
                    if (!IsDryFootprint(x + MathF.Cos(a) * 4.5f, z + MathF.Sin(a) * 4.5f, checkWalkable: true)) return false;
                }
                for (int s = 0; s < 16; s++)
                {
                    float a = (s / 16f) * MathF.PI * 2f;
                    if (!IsDryFootprint(x + MathF.Cos(a) * 9.0f, z + MathF.Sin(a) * 9.0f, checkWalkable: false)) return false;
                }

                for (int t = 0; t < Map.PlayerCount; t++)
                {
                    if (!Map.HasPlayerBase[t]) continue;
                    var bp = Map.PlayerBases[t];
                    if (Hypot(x - bp.X, z - bp.Z) < 62f) return false;
                }
                for (int ti = 0; ti < Map.ToriiSpots.Count; ti++)
                {
                    if (Hypot(x - Map.ToriiSpots[ti].X, z - Map.ToriiSpots[ti].Z) < 55f) return false;
                }
                for (int i = 0; i < SacredSites.Count; i++)
                {
                    if (Hypot(x - SacredSites[i].X, z - SacredSites[i].Z) < 88f) return false;
                }
                if (minBldgDist > 0f)
                {
                    for (int i = 0; i < Buildings.Count; i++)
                    {
                        var b = Buildings[i];
                        if (b.Hp <= 0f) continue;
                        if (Hypot(x - b.X, z - b.Z) < minBldgDist + b.Radius) return false;
                    }
                    // In pass 0 (strict), avoid placing a Sacred Site right on top of a Gold/Stone Mine, Berry Bush, or hostile wildlife/raiders!
                    if (minBldgDist >= 8f)
                    {
                        for (int ri = 0; ri < Resources.Count; ri++)
                        {
                            var rn = Resources[ri];
                            if (rn.Depleted || (rn.Kind != NatureKind.GoldMine && rn.Kind != NatureKind.StoneMine && rn.Kind != NatureKind.BerryBush)) continue;
                            if (Hypot(x - rn.X, z - rn.Z) < 13.0f) return false;
                        }
                        for (int ai = 0; ai < Animals.Count; ai++)
                        {
                            var an = Animals[ai];
                            if (an.Dead || !an.IsHostile) continue;
                            if (Hypot(x - an.X, z - an.Z) < 14.0f) return false;
                        }
                        for (int ui = 0; ui < Units.Count; ui++)
                        {
                            var un = Units[ui];
                            if (un.Hp <= 0f || un.Team != TeamConstants.NeutralShumon) continue;
                            if (Hypot(x - un.X, z - un.Z) < 16.0f) return false;
                        }
                    }
                }
                return true;
            }

            bool TryPlaceNear(float gx, float gz, float minBldgDist, out float outX, out float outZ)
            {
                for (float rad = 0f; rad <= 38f; rad += 2.5f)
                {
                    int steps = rad == 0f ? 1 : 16;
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

            var candidates = new List<Vec2>(32);

            Vec2[] symmetricAnchors =
            {
                new(0f, 0f), new(-96f, -96f), new(96f, 96f),
                new(-96f, 96f), new(96f, -96f),
                new(0f, -118f), new(0f, 118f), new(-118f, 0f), new(118f, 0f),
                new(-132f, -52f), new(132f, 52f), new(-52f, 132f), new(52f, -132f),
                new(-146f, 0f), new(146f, 0f), new(0f, -146f), new(0f, 146f),
                new(-138f, -124f), new(138f, 124f), new(-138f, 124f), new(138f, -124f),
                new(-68f, -148f), new(68f, 148f), new(-148f, 68f), new(148f, -68f),
            };
            candidates.AddRange(symmetricAnchors);

            // Pass 1: strict building clearance (9m); Pass 2: relaxed building clearance (4m) if map is crowded
            for (int pass = 0; pass < 2 && SacredSites.Count < 5; pass++)
            {
                float minBldgDist = pass == 0 ? 9f : 4f;
                for (int i = 0; i < candidates.Count && SacredSites.Count < 5; i++)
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

            // Guarantee a clean >= 12.5m tree-free sanctuary clearing around EVERY Sacred Site
            // (ONLY clear trees — NEVER delete a player's starting Berry Bushes or Gold/Stone Mines!)
            for (int ri = Resources.Count - 1; ri >= 0; ri--)
            {
                var rn = Resources[ri];
                if (!IsTreeKind(rn.Kind)) continue;
                for (int si = 0; si < SacredSites.Count; si++)
                {
                    var site = SacredSites[si];
                    if (Hypot(rn.X - site.X, rn.Z - site.Z) < 12.5f)
                    {
                        _resourceById.Remove(rn.Id);
                        Resources.RemoveAt(ri);
                        break;
                    }
                }
            }
        }

        private void UpdateSacredSites(float dt)
        {
            if (SacredSites.Count == 0) return;

            Span<int> present = stackalloc int[TeamConstants.MaxPlayableTeams];
            Span<bool> boosted = stackalloc bool[TeamConstants.MaxPlayableTeams];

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

                int activeTeam = -1;
                for (int t = 0; t < TeamConstants.MaxPlayableTeams; t++)
                {
                    if (present[t] > 0)
                    {
                        if (activeTeam < 0) activeTeam = t;
                    }
                }
                int distinctGroups = 0;
                for (int a = 0; a < TeamConstants.MaxPlayableTeams; a++)
                {
                    if (present[a] <= 0) continue;
                    bool alreadyGrouped = false;
                    for (int b = 0; b < a; b++)
                    {
                        if (present[b] > 0 && AreTeamsAllied(a, b)) { alreadyGrouped = true; break; }
                    }
                    if (!alreadyGrouped) distinctGroups++;
                }

                if (distinctGroups >= 2)
                {
                    site.Contested = true;
                }
                else if (distinctGroups == 1 && activeTeam >= 0)
                {
                    site.Contested = false;
                    bool anyBoost = false;
                    for (int t = 0; t < TeamConstants.MaxPlayableTeams; t++)
                        if (present[t] > 0 && boosted[t]) { anyBoost = true; break; }
                    float captureStep = (dt / 15f) * (anyBoost ? 1.45f : 1.0f);

                    if (site.OwnerTeam >= 0 && !AreTeamsAllied(site.OwnerTeam, activeTeam))
                    {
                        // Rival clan neutralizes & recaptures enemy-held Torii site!
                        site.CapturingTeam = activeTeam;
                        site.Progress = MathF.Max(0f, site.Progress - captureStep * 1.25f);
                        if (site.Progress <= 0f)
                        {
                            int prevOwner = site.OwnerTeam;
                            site.OwnerTeam = -1;
                            site.CapturingTeam = activeTeam;
                            EmitEvent(SimEventType.ToastNotice, prevOwner, site.X, Map.SampleHeight(site.X, site.Z) + 1.5f, site.Z, site.Id,
                                $"Враг перехватывает святыню «{site.Name}»!");
                        }
                    }
                    else if (site.OwnerTeam < 0)
                    {
                        if (site.CapturingTeam >= 0 && !AreTeamsAllied(site.CapturingTeam, activeTeam))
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

                // Passive Gold (+1.5/s) & Balanced Spirit (+0.35/s) trickle for uncontested owned Torii altar
                if (site.OwnerTeam >= 0 && !site.Contested && !Players[site.OwnerTeam].Defeated)
                {
                    var owner = Players[site.OwnerTeam];
                    owner.Resources.Gold += 1.5f * dt;
                    owner.Spirit = MathF.Min(owner.MaxSpirit, owner.Spirit + 0.35f * dt);
                }
            }

            // 5-Torii Sacred Victory Countdown ("Божественное Вознесение", 180s)
            // Disabled by default (pure Conquest mode) unless EnableSacredVictory == true; also disabled in Training/StressTest/solo!
            if (!Config.EnableSacredVictory || Config.Mode == GameMode.Training || Config.Mode == GameMode.StressTest400 ||
                _activeTeams.Length < 2 || SacredSites.Count < 5)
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
                    if (s.OwnerTeam < 0 || !AreTeamsAllied(t, s.OwnerTeam) || s.Contested || s.Progress < 1f - 1e-6f)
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
                    if (SacredVictoryTeam >= 0 && !AreTeamsAllied(SacredVictoryTeam, dominantTeam))
                        EmitEvent(SimEventType.SacredVictoryBroken, SacredVictoryTeam, anchor.X, anchorY, anchor.Z, -1, "");
                    if (SacredVictoryTeam < 0 || !AreTeamsAllied(SacredVictoryTeam, dominantTeam))
                    {
                        SacredVictoryTeam = dominantTeam;
                        SacredVictoryTimer = 180f;
                        EmitEvent(SimEventType.SacredVictoryStarted, dominantTeam, anchor.X, anchorY, anchor.Z, -1, "180");
                    }
                }
                if (Winner < 0)
                {
                    SacredVictoryTimer = MathF.Max(0f, SacredVictoryTimer - dt);
                    if (SacredVictoryTimer <= 0f)
                    {
                        byte winMask = 0;
                        for (int i = 0; i < _activeTeams.Length; i++)
                            if (AreTeamsAllied(dominantTeam, _activeTeams[i])) winMask |= (byte)(1 << _activeTeams[i]);
                        WinningTeamsMask = winMask;
                        WinningAllianceId = Players[dominantTeam].AllianceId;
                        Winner = AreTeamsAllied(dominantTeam, Config.LocalTeam) ? Config.LocalTeam : dominantTeam;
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
