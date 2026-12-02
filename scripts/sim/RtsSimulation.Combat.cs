using System;
using System.Collections.Generic;

namespace KamisOfSengoku.Sim
{
    public sealed partial class RtsSimulation
    {
        private readonly List<(UnitEntity unit, float dist)> _sortScratch = new(16);
        private readonly Dictionary<int, float> _unitStuckTimers = new(128);

        private void UpdateUnits(float dt)
        {
            // Snapshot count so newly spawned units (e.g. Akuryo emergence, Karma reinforcements)
            // never disrupt reverse iteration, and NEVER call Units.RemoveAt here (pruned in
            // PruneDespawnedUnits() BEFORE _spatial.Rebuild(Units) next tick!).
            int startCount = Units.Count;
            for (int i = startCount - 1; i >= 0; i--)
            {
                if (i >= Units.Count) continue;
                var u = Units[i];
                u.AnimTime += dt;

                // Dead unit despawn countdown (actual removal happens safely before _spatial.Rebuild next tick)
                if (u.Hp <= 0f)
                {
                    u.DeathTimer += dt;
                    continue;
                }

                if (u.GarrisonedInId >= 0) continue;
                if (!IsValidTeam(u.Team)) continue;

                // Timers & regen
                var stats = GameData.GetUnit(u.Kind);
                var player = Players[u.Team];

                if (u.HitFlashTimer > 0f) u.HitFlashTimer = MathF.Max(0f, u.HitFlashTimer - dt);
                if (u.AttackCooldown > 0f) u.AttackCooldown = MathF.Max(0f, u.AttackCooldown - dt);
                if (u.BuffTimer > 0f) u.BuffTimer = MathF.Max(0f, u.BuffTimer - dt);
                if (u.StunTimer > 0f) u.StunTimer = MathF.Max(0f, u.StunTimer - dt);
                if (u.SlowTimer > 0f) u.SlowTimer = MathF.Max(0f, u.SlowTimer - dt);
                if (u.InvulnerableTimer > 0f) u.InvulnerableTimer = MathF.Max(0f, u.InvulnerableTimer - dt);
                if (u.TranscendenceTimer > 0f) u.TranscendenceTimer = MathF.Max(0f, u.TranscendenceTimer - dt);
                if (u.CurseTimer > 0f) u.CurseTimer = MathF.Max(0f, u.CurseTimer - dt);
                if (u.SolarBuffTimer > 0f) u.SolarBuffTimer = MathF.Max(0f, u.SolarBuffTimer - dt);
                if (u.SmokeDashCooldown > 0f) u.SmokeDashCooldown = MathF.Max(0f, u.SmokeDashCooldown - dt);
                if (u.WarCryCooldown > 0f) u.WarCryCooldown = MathF.Max(0f, u.WarCryCooldown - dt);
                if (u.StealthTimer > 0f) u.StealthTimer = MathF.Max(0f, u.StealthTimer - dt);
                if (u.StealthCooldown > 0f) u.StealthCooldown = MathF.Max(0f, u.StealthCooldown - dt);
                if (u.HurtTimer > 0f) u.HurtTimer = MathF.Max(0f, u.HurtTimer - dt);
                if (u.FleeTimer > 0f) u.FleeTimer = MathF.Max(0f, u.FleeTimer - dt);

                // Flying & Shiro dismount timers
                if (u.FlyingTimer > 0f && u.Kind != UnitKind.KansaiDragon)
                {
                    u.FlyingTimer = MathF.Max(0f, u.FlyingTimer - dt);
                    if (u.FlyingTimer <= 0f && !Nav.IsWorldWalkable(u.X, u.Z))
                    {
                        var cell = Map.WorldToCell(u.X, u.Z);
                        if (Nav.TryFindNearestWalkableCell(cell.cx, cell.cz, out int sx, out int sz, 10))
                        {
                            var w = Map.CellToWorld(sx, sz);
                            u.X = w.X; u.Z = w.Z;
                        }
                    }
                }
                if (u.ShiroDismountedTimer > 0f)
                {
                    u.ShiroDismountedTimer = MathF.Max(0f, u.ShiroDismountedTimer - dt);
                    if (u.ShiroDismountedTimer <= 0f)
                        EmitEvent(SimEventType.HeroDragonReunite, u.Team, u.X, u.Y + 1.5f, u.Z, u.Id);
                }

                // Altar Hero mana & cooldown regen
                if (stats.IsAltarHero)
                {
                    for (int s = 0; s < 4; s++)
                        if (u.HeroSkillCooldowns[s] > 0f) u.HeroSkillCooldowns[s] = MathF.Max(0f, u.HeroSkillCooldowns[s] - dt);
                    float manaRegen = 2.6f + Math.Max(0, u.HeroLevel - 1) * 0.35f;
                    u.HeroMana = MathF.Min(u.HeroMaxMana, u.HeroMana + manaRegen * dt);
                }

                // Passive HP regen
                float regen = stats.RegenPerSec;
                if (u.Kind == UnitKind.Samurai || u.Kind == UnitKind.Sohei || u.Kind == UnitKind.UesugiYamabushi)
                    regen += GameData.GetCiv(player.Civ).Modifiers.SamuraiMonkRegen;
                if (stats.IsAltarHero)
                {
                    foreach (var tid in player.ResearchedTechs)
                        regen += GameData.GetTech(tid).Effects.HeroRegenBonus;
                }
                if (regen > 0f && u.Hp < u.MaxHp)
                    u.Hp = MathF.Min(u.MaxHp, u.Hp + regen * dt);

                // Dzumamoto Orbs of Harmony mass regen
                if (u.RegenOrbTimer > 0f)
                {
                    u.RegenOrbTimer = MathF.Max(0f, u.RegenOrbTimer - dt);
                    u.RegenOrbTickTimer -= dt;
                    if (u.RegenOrbTickTimer <= 0f)
                    {
                        u.RegenOrbTickTimer = 0.5f;
                        u.Hp = MathF.Min(u.MaxHp, u.Hp + 5.5f);
                    }
                }

                // Burn DoT (never blame Team 0 when unknown burn ticks on NeutralPeasants!)
                if (u.BurnTimer > 0f)
                {
                    u.BurnTimer = MathF.Max(0f, u.BurnTimer - dt);
                    u.BurnTickTimer -= dt;
                    if (u.BurnTickTimer <= 0f)
                    {
                        u.BurnTickTimer = 0.5f;
                        int burnSrc = u.Team == TeamConstants.NeutralPeasants
                            ? TeamConstants.NeutralShumon
                            : (u.Team == 0 ? 1 : 0);
                        ApplyDamageToUnit(u, 4f, DamageType.Spirit, burnSrc, 0.14f, true);
                        if (u.Hp <= 0f) continue;
                    }
                }

                // Jorogumo Venom Poison DoT
                if (u.PoisonTimer > 0f)
                {
                    u.PoisonTimer = MathF.Max(0f, u.PoisonTimer - dt);
                    u.PoisonTickTimer -= dt;
                    if (u.PoisonTickTimer <= 0f)
                    {
                        u.PoisonTickTimer = 0.5f;
                        int srcTeam = u.PoisonSourceTeam >= 0
                            ? u.PoisonSourceTeam
                            : (u.Team == TeamConstants.NeutralPeasants ? TeamConstants.NeutralShumon : (u.Team == 0 ? 1 : 0));
                        ApplyDamageToUnit(u, MathF.Max(1f, u.PoisonDps * 0.5f), DamageType.Spirit, srcTeam, 0.12f, false);
                        EmitEvent(SimEventType.DemonPoisonTick, srcTeam, u.X, u.Y + 0.8f, u.Z, u.Id);
                        if (u.Hp <= 0f) continue;
                    }
                }

                // Demon Copy burning aura (Onijutsu Ult)
                if (u.IsDemonCopy)
                {
                    u.DemonFireAuraTick -= dt;
                    if (u.DemonFireAuraTick <= 0f)
                    {
                        u.DemonFireAuraTick = 0.6f;
                        _spatial.QueryRadius(u.X, u.Z, 2.8f, Units, _fireAuraScratch);
                        CopySpatialUnits(_fireAuraScratch, _fireAuraTargets);
                        for (int k = 0; k < _fireAuraTargets.Count; k++)
                        {
                            var enemy = _fireAuraTargets[k];
                            if (AreTeamsHostile(u.Team, enemy.Team) && enemy.Hp > 0f && !enemy.FireImmune)
                            {
                                ApplyDamageToUnit(enemy, 5f, DamageType.Spirit, u.Team, 0.14f, true, u.Id);
                                IgniteUnit(enemy, 4.0f);
                            }
                        }
                    }
                }

                // Temporary summoned unit lifetime
                if (u.SummonTimer > 0f)
                {
                    u.SummonTimer -= dt;
                    if (u.SummonTimer <= 0f)
                    {
                        if (u.Kind == UnitKind.KansaiDragon && u.DragonOwnerHeroId >= 0 &&
                            _unitById.TryGetValue(u.DragonOwnerHeroId, out var ownerShiro) && ownerShiro.Hp > 0f)
                        {
                            ownerShiro.ShiroDismountedTimer = 0f;
                            EmitEvent(SimEventType.HeroDragonReunite, ownerShiro.Team, ownerShiro.X, ownerShiro.Y + 1.5f, ownerShiro.Z, ownerShiro.Id);
                        }
                        u.Hp = 0f;
                        u.AnimState = UnitAnimState.Death;
                        u.DeathTimer = DeathDespawnSeconds;
                        continue;
                    }
                }

                // Possessed host timer expiration (15s -> spirit emerges & host returns to original team)
                if (u.PossessedByTeam >= 0)
                {
                    u.PossessedTimer -= dt;
                    if (u.PossessedTimer <= 0f)
                    {
                        int spiritTeam = u.PossessedByTeam;
                        int origTeam = u.PossessedOriginalTeam >= 0 ? u.PossessedOriginalTeam : u.Team;
                        float spiritHp = MathF.Min(GameData.GetUnit(UnitKind.DemonAkuryo).Hp, MathF.Max(85f, u.PossessedSpiritHp));
                        u.PossessedByTeam = -1;
                        u.PossessedOriginalTeam = -1;
                        u.PossessedTimer = 0f;
                        u.Team = origTeam;
                        u.Selected = false;
                        u.IsAutoAcquireOrder = false;
                        CancelPendingAttack(u);
                        u.Order = new UnitOrder { Kind = OrderKind.Idle };
                        u.Waypoints.Clear();

                        float ex = Math.Clamp(u.X + 1.2f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        float ez = Math.Clamp(u.Z + 1.2f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        if (!Nav.IsWorldWalkable(ex, ez)) { ex = u.X; ez = u.Z; }
                        var emerged = SpawnUnitEntity(spiritTeam, UnitKind.DemonAkuryo, ex, ez, u.Rotation);
                        emerged.Hp = spiritHp;
                        emerged.PossessionUsed = true;
                        RecomputePopulation(origTeam);
                        RecomputePopulation(spiritTeam);
                        EmitEvent(SimEventType.DemonPossessEmerge, spiritTeam, emerged.X, emerged.Y + 0.9f, emerged.Z, emerged.Id);
                    }
                }

                // Onijutsu delayed Terracotta Horde spawn frame
                if (u.PendingSummonTimer > 0f)
                {
                    u.PendingSummonTimer -= dt;
                    if (u.PendingSummonTimer <= 0f)
                        SpawnTerracottaHorde(u);
                }

                // Emerge / Statue / Awaken cinematic lock
                if (u.EmergeTimer > 0f)
                {
                    u.EmergeTimer = MathF.Max(0f, u.EmergeTimer - dt);
                    u.AnimState = UnitAnimState.Emerge;
                    if (u.EmergeTimer <= 0f && u.AwakenDelay > 0f) u.AnimState = UnitAnimState.Statue;
                    continue;
                }
                if (u.AwakenDelay > 0f)
                {
                    u.AwakenDelay -= dt;
                    u.AnimState = UnitAnimState.Statue;
                    if (u.AwakenDelay <= 0f)
                    {
                        u.EyesAwakened = true;
                        u.AwakenTimer = 0.45f;
                        u.AnimState = UnitAnimState.Awaken;
                        EmitEvent(SimEventType.TerracottaEyeIgnite, u.Team, u.X, u.Y + 1.4f, u.Z, u.Id);
                    }
                    continue;
                }
                if (u.AwakenTimer > 0f)
                {
                    u.AwakenTimer = MathF.Max(0f, u.AwakenTimer - dt);
                    u.AnimState = UnitAnimState.Awaken;
                    continue;
                }

                // Onijutsu Devour grab -> lift -> chomp progression (1.28s)
                if (u.DevourVictimId >= 0)
                {
                    u.DevourProgress = MathF.Min(1.0f, u.DevourProgress + dt / 1.28f);
                    bool hasVictim = _unitById.TryGetValue(u.DevourVictimId, out var vic);
                    if (!hasVictim || vic == null || vic.Hp <= 0f)
                    {
                        if (u.DevourProgress >= 1f) { u.DevourVictimId = -1; u.DevourProgress = 0f; u.DevourChomped = false; }
                    }
                    else if (u.DevourProgress >= 0.72f && !u.DevourChomped)
                    {
                        u.DevourChomped = true;
                        float heal = MathF.Round(90f + vic.MaxHp * 0.25f);
                        u.Hp = MathF.Min(u.MaxHp, u.Hp + heal);
                        vic.DevouredByHeroId = -1;
                        vic.InvulnerableTimer = 0f;
                        ApplyDamageToUnit(vic, vic.Hp + 9999f, DamageType.Spirit, u.Team, 0.25f, false, u.Id);
                        vic.DeathTimer = DeathDespawnSeconds + 0.5f;
                        GrantHeroXpNear(u.Team, u.X, u.Z, 22f);
                        EmitEvent(SimEventType.HeroDevour, u.Team, u.X + MathF.Sin(u.Rotation) * 0.55f, u.Y + 2.55f, u.Z + MathF.Cos(u.Rotation) * 0.55f, u.Id, $"+{heal}");
                    }
                    if (u.DevourProgress >= 1f) { u.DevourVictimId = -1; u.DevourProgress = 0f; u.DevourChomped = false; }
                }

                // Release stale possession lock if diving spirit died/disappeared
                if (u.BeingPossessedById >= 0)
                {
                    if (!_unitById.TryGetValue(u.BeingPossessedById, out var poss) || poss.Hp <= 0f || poss.PossessingTargetId != u.Id)
                        u.BeingPossessedById = -1;
                }

                // Helpless victim being devoured or possessed
                if (u.DevouredByHeroId >= 0 || u.BeingPossessedById >= 0)
                {
                    u.Vx = 0f; u.Vz = 0f;
                    continue;
                }

                // Akuryo 0.72s cinematic possession dive
                if (u.PossessingTargetId >= 0)
                {
                    UpdateAkuryoPossessionDive(u, dt);
                    continue;
                }

                // 0.5-second Demon Feast after every mortal kill (ALL Demons)
                if (u.DemonFeastTimer > 0f)
                {
                    u.DemonFeastTimer = MathF.Max(0f, u.DemonFeastTimer - dt);
                    CancelPendingAttack(u);
                    u.Vx = 0f;
                    u.Vz = 0f;
                    u.AnimState = UnitAnimState.Eat;
                    u.Y = Map.SampleHeight(u.X, u.Z);
                    continue;
                }

                // Demon Jorogumo metamorphosis & corpse-eat state
                if (u.Kind == UnitKind.DemonJorogumo)
                {
                    UpdateJorogumoState(u, dt);
                    if (u.JorogumoEatTimer > 0f)
                    {
                        CancelPendingAttack(u);
                        u.Vx = 0f; u.Vz = 0f;
                        u.AnimState = UnitAnimState.Eat;
                        u.Y = Map.SampleHeight(u.X, u.Z);
                        continue;
                    }
                    if (u.JorogumoMorphTimer > 0f)
                    {
                        u.AnimState = UnitAnimState.Transform;
                        if (u.JorogumoMorphTimer > 0.35f)
                        {
                            u.Vx = 0f; u.Vz = 0f;
                            u.Y = Map.SampleHeight(u.X, u.Z);
                            continue;
                        }
                    }
                }

                // Demon Ondeko cursed dance soul-drain + parallel spinning AoE
                if (u.Kind == UnitKind.DemonOndeko)
                {
                    UpdateOndekoState(u, dt);
                    if (u.DemonFeastTimer > 0f)
                    {
                        u.AnimState = UnitAnimState.Eat;
                        u.Y = Map.SampleHeight(u.X, u.Z);
                        continue;
                    }
                }

                // Dancing trance victim (held by Ondeko)
                if (u.DanceTranceTimer > 0f)
                {
                    u.DanceTranceTimer = MathF.Max(0f, u.DanceTranceTimer - dt);
                    u.AnimState = UnitAnimState.DanceSpin;
                    u.Vx = 0f; u.Vz = 0f;
                    if (u.DanceTranceTimer <= 0f) u.DanceDrainedById = -1;
                    continue;
                }

                // Demon Suuiba backline blood-leap
                if (u.Kind == UnitKind.DemonSuuiba && UpdateSuuibaLeap(u, dt))
                    continue;

                // Apply knockback decay
                if (MathF.Abs(u.KnockVx) > 0.05f || MathF.Abs(u.KnockVz) > 0.05f)
                {
                    float nx = Math.Clamp(u.X + u.KnockVx * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float nz = Math.Clamp(u.Z + u.KnockVz * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    if (IsUnitFlying(u) || Nav.IsWorldWalkable(nx, nz)) { u.X = nx; u.Z = nz; }
                    ResolveSolidBuildingCollision(u);
                    float decay = MathF.Exp(-8.5f * dt);
                    u.KnockVx *= decay;
                    u.KnockVz *= decay;
                }

                // Hero cast animation lock
                if (u.HeroCastAnimTimer > 0f)
                {
                    u.HeroCastAnimTimer = MathF.Max(0f, u.HeroCastAnimTimer - dt);
                    u.AnimState = u.HeroCastAnimState;
                    continue;
                }

                if (u.StunTimer > 0f || u.GrappledByAnimalId >= 0)
                {
                    u.Vx = 0f; u.Vz = 0f;
                    CancelPendingAttack(u);
                    continue;
                }

                // Sohei / Yamabushi healing pulse
                if (stats.HealRadius > 0f && stats.HealRate > 0f && (Tick + u.Id) % 20 == 0)
                {
                    float healMult = 1f;
                    foreach (var tid in player.ResearchedTechs)
                        healMult *= GameData.GetTech(tid).Effects.ShrineHealMultiplier;
                    _spatial.QueryRadius(u.X, u.Z, stats.HealRadius, Units, _spatialScratch);
                    int unitCount = Units.Count;
                    bool healedAny = false;
                    for (int k = 0; k < _spatialScratch.Count; k++)
                    {
                        int idx = _spatialScratch[k];
                        if ((uint)idx >= (uint)unitCount) continue;
                        var ally = Units[idx];
                        if (ally.Team == u.Team && ally.Hp > 0f && ally.Hp < ally.MaxHp)
                        {
                            ally.Hp = MathF.Min(ally.MaxHp, ally.Hp + stats.HealRate * healMult);
                            healedAny = true;
                        }
                    }
                    if (healedAny) EmitEvent(SimEventType.HealPulse, u.Team, u.X, u.Y + 1.2f, u.Z, u.Id);
                }

                // Pending attack windup resolution
                if (u.PendingAttackTimer > 0f)
                {
                    u.PendingAttackTimer -= dt;
                    if (u.PendingAttackTimer <= 0f)
                        ResolvePendingAttack(u);
                    continue;
                }

                // Devour chase trigger
                if (u.DevourTargetUnitId >= 0)
                {
                    if (_unitById.TryGetValue(u.DevourTargetUnitId, out var dv) && dv.Hp > 0f && dv.GarrisonedInId < 0)
                    {
                        if (Hypot(dv.X - u.X, dv.Z - u.Z) <= 4.35f + dv.Radius)
                        {
                            ExecuteHeroDevour(u, dv);
                            continue;
                        }
                    }
                    else
                    {
                        u.DevourTargetUnitId = -1;
                    }
                }

                // Process current unit order
                ProcessUnitOrder(u, stats, dt);

                // Every-tick anti-trap guard: guarantee NO grounded unit is ever trapped inside a solid building!
                if (!IsUnitFlying(u) && u.GarrisonedInId < 0)
                    ResolveSolidBuildingCollision(u);

                // Update ground/flight altitude
                float groundH = Map.SampleHeight(u.X, u.Z);
                u.Y = IsUnitFlying(u) ? groundH + 3.2f : groundH;
                if (u.Kind == UnitKind.DemonJorogumo && u.JorogumoMorphTimer > 0f && u.DemonFeastTimer <= 0f &&
                    u.AnimState != UnitAnimState.Attack && u.AnimState != UnitAnimState.Attack2)
                {
                    u.AnimState = UnitAnimState.Transform;
                }
                if (u.Kind == UnitKind.DemonOndeko && u.OndekoSpinning && u.DemonFeastTimer <= 0f)
                    u.AnimState = UnitAnimState.DanceSpin;
            }
        }

        private bool TryAdvanceQueuedOrder(UnitEntity u)
        {
            while (u.QueuedOrders.Count > 0)
            {
                var next = u.QueuedOrders[0];
                u.QueuedOrders.RemoveAt(0);

                switch (next.Kind)
                {
                    case OrderKind.Build:
                        if (_buildingById.TryGetValue(next.TargetId, out var bb) && bb.Hp > 0f && !bb.IsConstructed)
                        {
                            u.IsAutoAcquireOrder = false;
                            u.Order = new UnitOrder { Kind = OrderKind.Build, TargetId = bb.Id, HasTargetPos = true, TargetPos = new Vec2(bb.X, bb.Z) };
                            AssignUnitPath(u, bb.X, bb.Z, false);
                            return true;
                        }
                        break;

                    case OrderKind.Repair:
                        if (_buildingById.TryGetValue(next.TargetId, out var rb) && rb.Hp > 0f && (!rb.IsConstructed || rb.Hp < rb.MaxHp))
                        {
                            u.IsAutoAcquireOrder = false;
                            u.Order = new UnitOrder { Kind = rb.IsConstructed ? OrderKind.Repair : OrderKind.Build, TargetId = rb.Id, HasTargetPos = true, TargetPos = new Vec2(rb.X, rb.Z) };
                            AssignUnitPath(u, rb.X, rb.Z, false);
                            return true;
                        }
                        break;

                    case OrderKind.Move:
                    case OrderKind.AttackMove:
                        if (next.HasTargetPos)
                        {
                            u.IsAutoAcquireOrder = false;
                            u.GuardPos = next.TargetPos;
                            u.HasGuardPos = true;
                            u.Order = next;
                            AssignUnitPath(u, next.TargetPos.X, next.TargetPos.Z, false);
                            return true;
                        }
                        break;

                    case OrderKind.Gather:
                        if (_buildingById.TryGetValue(next.TargetId, out var farm) && farm.Kind == BuildingKind.Farm && farm.Hp > 0f)
                        {
                            bool occupied = false;
                            for (int j = 0; j < Units.Count; j++)
                            {
                                var o = Units[j];
                                if (o.Id != u.Id && o.Hp > 0f && o.Order.Kind == OrderKind.Gather && o.Order.TargetId == farm.Id)
                                { occupied = true; break; }
                            }
                            if (!occupied)
                            {
                                u.HasTargetGatherKind = true;
                                u.TargetGatherKind = ResourceKind.Food;
                                u.LastGatherNodeId = farm.Id;
                                u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = farm.Id, HasTargetPos = true, TargetPos = new Vec2(farm.X, farm.Z) };
                                AssignUnitPath(u, farm.X, farm.Z, false);
                                return true;
                            }
                        }
                        else if (_resourceById.TryGetValue(next.TargetId, out var node) && !node.Depleted && node.Amount > 0f)
                        {
                            AssignGatherNode(u, node);
                            return true;
                        }
                        break;

                    case OrderKind.AttackUnit:
                        if (_unitById.TryGetValue(next.TargetId, out var tu) && tu.Hp > 0f && tu.GarrisonedInId < 0 && AreTeamsHostile(u.Team, tu.Team))
                        {
                            u.IsAutoAcquireOrder = false;
                            u.HasGuardPos = false;
                            u.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = tu.Id, HasTargetPos = true, TargetPos = new Vec2(tu.X, tu.Z) };
                            AssignUnitPath(u, tu.X, tu.Z, false);
                            return true;
                        }
                        break;

                    case OrderKind.AttackBuilding:
                        if (_buildingById.TryGetValue(next.TargetId, out var tb) && tb.Hp > 0f && AreTeamsHostile(u.Team, tb.Team))
                        {
                            u.IsAutoAcquireOrder = false;
                            u.HasGuardPos = false;
                            u.Order = new UnitOrder { Kind = OrderKind.AttackBuilding, TargetId = tb.Id, HasTargetPos = true, TargetPos = new Vec2(tb.X, tb.Z) };
                            AssignUnitPath(u, tb.X, tb.Z, false);
                            return true;
                        }
                        break;

                    case OrderKind.AttackAnimal:
                        if (_animalById.TryGetValue(next.TargetId, out var ta) && !ta.Dead && !ta.IsSacred)
                        {
                            u.IsAutoAcquireOrder = false;
                            u.HasGuardPos = false;
                            u.Order = new UnitOrder { Kind = OrderKind.AttackAnimal, TargetId = ta.Id, HasTargetPos = true, TargetPos = new Vec2(ta.X, ta.Z) };
                            AssignUnitPath(u, ta.X, ta.Z, false);
                            return true;
                        }
                        break;
                }
            }
            return false;
        }

        private void ProcessUnitOrder(UnitEntity u, UnitStats stats, float dt)
        {
            switch (u.Order.Kind)
            {
                case OrderKind.Idle:
                    if (u.QueuedOrders.Count > 0 && TryAdvanceQueuedOrder(u)) break;
                    u.Vx = 0f; u.Vz = 0f;
                    if (u.Kind == UnitKind.PeacefulPeasant || u.Kind == UnitKind.EdoiaVillager)
                    {
                        UpdatePeasantAmbientIdle(u, dt);
                        break;
                    }
                    u.AnimState = IsUnitFlying(u) ? UnitAnimState.Fly : UnitAnimState.Idle;
                    u.GatherTool = VillagerTool.None;
                    if (u.Kind != UnitKind.Villager && u.Kind != UnitKind.QuestWife &&
                        stats.Attack > 0f && SunmoPeaceTimer <= 0f && (Tick + u.Id) % 5 == 0)
                    {
                        TryAutoAcquireTarget(u, stats);
                    }
                    break;

                case OrderKind.Move:
                case OrderKind.AttackMove:
                    if (u.Order.Kind == OrderKind.AttackMove && stats.Attack > 0f && SunmoPeaceTimer <= 0f && (Tick + u.Id) % 4 == 0)
                    {
                        if (TryAutoAcquireTarget(u, stats)) return;
                    }
                    if (!MoveAlongWaypoints(u, stats, dt))
                    {
                        if (TryAdvanceQueuedOrder(u)) break;
                        u.Order = new UnitOrder { Kind = OrderKind.Idle };
                        if (u.Kind == UnitKind.PeacefulPeasant || u.Kind == UnitKind.EdoiaVillager)
                        {
                            _peasantAmbientTimers[u.Id] = 4.0f + _rng.NextFloat() * 5.0f;
                            float roll = _rng.NextFloat();
                            _peasantIdleTask[u.Id] = roll < 0.45f ? UnitAnimState.Farm : roll < 0.75f ? UnitAnimState.Forage : UnitAnimState.Idle;
                            u.AnimState = _peasantIdleTask[u.Id];
                        }
                        else
                        {
                            u.AnimState = IsUnitFlying(u) ? UnitAnimState.Fly : UnitAnimState.Idle;
                        }
                    }
                    break;

                case OrderKind.Patrol:
                    if (stats.Attack > 0f && SunmoPeaceTimer <= 0f && (Tick + u.Id) % 5 == 0 && TryAutoAcquireTarget(u, stats)) return;
                    if (!MoveAlongWaypoints(u, stats, dt))
                    {
                        u.Order.PatrolForward = !u.Order.PatrolForward;
                        var nextDest = u.Order.PatrolForward ? u.Order.PatrolEnd : u.Order.PatrolStart;
                        AssignUnitPath(u, nextDest.X, nextDest.Z, false);
                    }
                    break;

                case OrderKind.AttackUnit:
                    ProcessAttackUnitOrder(u, stats, dt);
                    break;

                case OrderKind.AttackBuilding:
                    ProcessAttackBuildingOrder(u, stats, dt);
                    break;

                case OrderKind.AttackAnimal:
                    ProcessAttackAnimalOrder(u, stats, dt);
                    break;

                case OrderKind.Gather:
                    ProcessGatherOrder(u, stats, dt);
                    break;

                case OrderKind.ReturnResource:
                    ProcessReturnResourceOrder(u, stats, dt);
                    break;

                case OrderKind.Build:
                case OrderKind.Repair:
                    ProcessBuildRepairOrder(u, stats, dt);
                    break;

                case OrderKind.Garrison:
                    ProcessGarrisonOrder(u, stats, dt);
                    break;
            }
        }

        private bool IsSpotClearOfSolidBuildings(float x, float z, float clearancePad)
        {
            for (int bi = 0; bi < Buildings.Count; bi++)
            {
                var b = Buildings[bi];
                if (b.Hp <= 0f || b.Kind == BuildingKind.Farm) continue;
                if (b.Kind == BuildingKind.Gate && b.IsConstructed && !b.GateLocked) continue;
                float minD = b.Radius + clearancePad;
                float dx = x - b.X;
                float dz = z - b.Z;
                if (dx * dx + dz * dz < minD * minD) return false;
            }
            return true;
        }

        private void ResolveSolidBuildingCollision(UnitEntity u)
        {
            if (IsUnitFlying(u) || u.GarrisonedInId >= 0) return;
            int skipGarrisonId = u.Order.Kind == OrderKind.Garrison ? u.Order.TargetId : -1;
            bool pushed = false;

            for (int pass = 0; pass < 2; pass++)
            {
                bool passHit = false;
                for (int bi = 0; bi < Buildings.Count; bi++)
                {
                    var b = Buildings[bi];
                    if (b.Hp <= 0f || b.Id == skipGarrisonId || b.Kind == BuildingKind.Farm) continue;
                    if (b.Kind == BuildingKind.Gate && b.IsConstructed && !b.GateLocked) continue;

                    float minDist = b.Radius + u.Radius + 0.25f;
                    float bdx = u.X - b.X;
                    float bdz = u.Z - b.Z;
                    float distSq = bdx * bdx + bdz * bdz;
                    if (distSq >= minDist * minDist) continue;

                    float dist = MathF.Sqrt(distSq);
                    float nx, nz;
                    if (dist > 1e-4f)
                    {
                        nx = bdx / dist;
                        nz = bdz / dist;
                    }
                    else
                    {
                        float ang = ((unchecked((uint)u.Id * 2654435761u)) % 360u) * (MathF.PI / 180f);
                        nx = MathF.Cos(ang);
                        nz = MathF.Sin(ang);
                    }
                    u.X = Math.Clamp(b.X + nx * minDist, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    u.Z = Math.Clamp(b.Z + nz * minDist, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    passHit = true;
                    pushed = true;
                }
                if (!passHit) break;
            }

            // If boxed in between adjacent buildings or pushed onto a blocked nav cell, eject cleanly to nearest walkable cell!
            if (pushed && (!IsSpotClearOfSolidBuildings(u.X, u.Z, u.Radius + 0.20f) || !Nav.IsWorldWalkable(u.X, u.Z)))
            {
                var cell = Map.WorldToCell(u.X, u.Z);
                if (Nav.TryFindNearestWalkableCell(cell.cx, cell.cz, out int wcx, out int wcz, 12))
                {
                    var w = Map.CellToWorld(wcx, wcz);
                    if (IsSpotClearOfSolidBuildings(w.X, w.Z, u.Radius + 0.15f))
                    {
                        u.X = Math.Clamp(w.X, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        u.Z = Math.Clamp(w.Z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    }
                }
            }
        }

        private void UpdatePeasantAmbientIdle(UnitEntity u, float dt)
        {
            if (!u.HasHomePos)
            {
                u.HasHomePos = true;
                u.HomePos = new Vec2(u.X, u.Z);
            }
            ResolveSolidBuildingCollision(u);

            if (!_peasantAmbientTimers.TryGetValue(u.Id, out float timer))
            {
                timer = 1.4f + _rng.NextFloat() * 4.8f;
                float r0 = _rng.NextFloat();
                _peasantIdleTask[u.Id] = r0 < 0.45f ? UnitAnimState.Farm : r0 < 0.75f ? UnitAnimState.Forage : UnitAnimState.Idle;
            }

            timer -= dt;
            if (timer > 0f)
            {
                _peasantAmbientTimers[u.Id] = timer;
                var task = _peasantIdleTask.TryGetValue(u.Id, out var t) ? t : UnitAnimState.Idle;
                u.AnimState = task;
                u.GatherTool = task == UnitAnimState.Farm ? VillagerTool.Hoe
                    : task == UnitAnimState.Forage ? VillagerTool.Basket : VillagerTool.None;
                return;
            }

            // Pick a peaceful stroll destination 2.5-6.5m around HomePos strictly clear of houses/mills
            // and route around buildings using A* pathfinding!
            _peasantAmbientTimers[u.Id] = 4.0f + _rng.NextFloat() * 5.0f;
            float baseAng = _rng.NextFloat() * MathF.PI * 2f;
            for (int attempt = 0; attempt < 12; attempt++)
            {
                float ang = baseAng + attempt * (MathF.PI / 6f);
                float dist = 2.5f + _rng.NextFloat() * 4.0f;
                float tx = Math.Clamp(u.HomePos.X + MathF.Cos(ang) * dist, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                float tz = Math.Clamp(u.HomePos.Z + MathF.Sin(ang) * dist, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                if (!Nav.IsWorldWalkable(tx, tz) || !IsSpotClearOfSolidBuildings(tx, tz, 1.8f) || Hypot(tx - u.X, tz - u.Z) < 1.6f)
                    continue;

                u.GatherTool = VillagerTool.None;
                _unitStuckTimers[u.Id] = 0f;
                u.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = new Vec2(tx, tz), TargetId = -1 };
                AssignUnitPath(u, tx, tz, false);
                if (u.Waypoints.Count == 0) u.Waypoints.Add(new Vec2(tx, tz));
                return;
            }

            // Stay and tend crops if surrounded
            u.AnimState = UnitAnimState.Farm;
            u.GatherTool = VillagerTool.Hoe;
        }

        private void TriggerPeasantFlee(UnitEntity peasant, int attackerTeam)
        {
            if (peasant.Hp <= 0f || peasant.FleeTimer > 1.2f) return;
            peasant.FleeTimer = 3.2f;
            peasant.GatherTool = VillagerTool.None;

            // Flee away from nearest hostile unit using dedicated _retaliateScratch (zero overlap)
            UnitEntity? threat = null;
            float bestD = 14f;
            _spatial.QueryRadius(peasant.X, peasant.Z, 14f, Units, _retaliateScratch);
            int unitCount = Units.Count;
            for (int k = 0; k < _retaliateScratch.Count; k++)
            {
                int idx = _retaliateScratch[k];
                if ((uint)idx >= (uint)unitCount) continue;
                var cand = Units[idx];
                if (cand.Hp <= 0f || cand.GarrisonedInId >= 0 || cand.Team == peasant.Team || cand.Team == TeamConstants.NeutralPeasants) continue;
                if (cand.Team == attackerTeam || AreTeamsHostile(cand.Team, peasant.Team))
                {
                    float d = Hypot(cand.X - peasant.X, cand.Z - peasant.Z);
                    if (d < bestD) { bestD = d; threat = cand; }
                }
            }

            float awayAng = threat != null
                ? MathF.Atan2(peasant.Z - threat.Z, peasant.X - threat.X)
                : _rng.NextFloat() * MathF.PI * 2f;

            for (int attempt = 0; attempt < 8; attempt++)
            {
                float ang = awayAng + (attempt == 0 ? 0f : (attempt % 2 == 1 ? 0.55f : -0.55f) * ((attempt + 1) / 2));
                float fx = Math.Clamp(peasant.X + MathF.Cos(ang) * 7.5f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                float fz = Math.Clamp(peasant.Z + MathF.Sin(ang) * 7.5f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                if (!Nav.IsWorldWalkable(fx, fz) || !IsSpotClearOfSolidBuildings(fx, fz, 1.4f)) continue;
                _unitStuckTimers[peasant.Id] = 0f;
                peasant.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = new Vec2(fx, fz), TargetId = -1 };
                AssignUnitPath(peasant, fx, fz, false);
                if (peasant.Waypoints.Count == 0) peasant.Waypoints.Add(new Vec2(fx, fz));
                break;
            }
        }

        private bool TryAutoAcquireTarget(UnitEntity u, UnitStats stats)
        {
            if (u.Kind == UnitKind.Villager || stats.Attack <= 0f) return false;

            float effRange = GetEffectiveUnitRange(u);
            if (u.Kind == UnitKind.DemonAkuryo && !u.PossessionUsed)
                effRange = MathF.Max(effRange, 4.8f);

            float aggroRange = u.Stance == Stance.StandGround ? effRange
                : u.Stance == Stance.Defensive ? MathF.Max(effRange + 3f, 8.5f)
                : MathF.Max(effRange + 5f, 13.5f);

            // Prioritize threatening enemy combat units first, then enemy villagers, NEVER unprovoked neutrals
            var enemy = FindNearestHostileUnit(
                u.X, u.Z, u.Team, aggroRange, stats.MinRange, !IsMeleeOnlyAttacker(u.Kind),
                allowNeutralShumon: false, prioritizeCombat: true);
            if (enemy != null)
            {
                // Akuryo immediately initiates 0.72s possession dive when closing within 4.8m
                if (CanAkuryoPossess(u, enemy) && Hypot(enemy.X - u.X, enemy.Z - u.Z) <= 4.8f)
                {
                    StartAkuryoPossessionDive(u, enemy);
                    return true;
                }

                if (!u.HasGuardPos || u.Order.Kind == OrderKind.AttackMove || u.Order.Kind == OrderKind.Patrol)
                {
                    u.GuardPos = new Vec2(u.X, u.Z);
                    u.HasGuardPos = true;
                }
                u.IsAutoAcquireOrder = true;
                u.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = enemy.Id, HasTargetPos = true, TargetPos = new Vec2(enemy.X, enemy.Z) };
                if (u.Stance != Stance.StandGround) AssignUnitPath(u, enemy.X, enemy.Z, false);
                return true;
            }

            // Enemy buildings LAST (and never unprovoked neutral buildings)
            var enemyBldg = FindNearestHostileBuilding(u.X, u.Z, u.Team, aggroRange, allowNeutralShumon: false);
            if (enemyBldg != null)
            {
                if (!u.HasGuardPos || u.Order.Kind == OrderKind.AttackMove || u.Order.Kind == OrderKind.Patrol)
                {
                    u.GuardPos = new Vec2(u.X, u.Z);
                    u.HasGuardPos = true;
                }
                u.IsAutoAcquireOrder = true;
                u.Order = new UnitOrder { Kind = OrderKind.AttackBuilding, TargetId = enemyBldg.Id, HasTargetPos = true, TargetPos = new Vec2(enemyBldg.X, enemyBldg.Z) };
                if (u.Stance != Stance.StandGround) AssignUnitPath(u, enemyBldg.X, enemyBldg.Z, false);
                return true;
            }
            return false;
        }

        private void ProcessAttackUnitOrder(UnitEntity u, UnitStats stats, float dt)
        {
            if (SunmoPeaceTimer > 0f || !_unitById.TryGetValue(u.Order.TargetId, out var target) ||
                target.Hp <= 0f || target.GarrisonedInId >= 0 || !AreTeamsHostile(u.Team, target.Team) ||
                (target.StealthTimer > 0f && target.Team != u.Team))
            {
                u.IsAutoAcquireOrder = false;
                if (TryAdvanceQueuedOrder(u)) return;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                if (SunmoPeaceTimer <= 0f && u.Kind != UnitKind.Villager && stats.Attack > 0f)
                    TryAutoAcquireTarget(u, stats);
                return;
            }
            if (IsAirborneUnit(target) && IsMeleeOnlyAttacker(u.Kind))
            {
                u.IsAutoAcquireOrder = false;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            if (u.Kind == UnitKind.DemonAkuryo && !u.PossessionUsed &&
                target.BeingPossessedById >= 0 && target.BeingPossessedById != u.Id)
            {
                u.IsAutoAcquireOrder = false;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }

            // Auto-acquired targets respect leash distance around GuardPos so armies never chase across the map
            if (u.IsAutoAcquireOrder && u.HasGuardPos && u.Stance != Stance.StandGround)
            {
                float leash = u.Stance == Stance.Defensive ? 10f : 15f;
                if (Hypot(u.X - u.GuardPos.X, u.Z - u.GuardPos.Z) > leash)
                {
                    CancelPendingAttack(u);
                    u.IsAutoAcquireOrder = false;
                    u.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = u.GuardPos, TargetId = -1 };
                    AssignUnitPath(u, u.GuardPos.X, u.GuardPos.Z, false);
                    return;
                }
            }

            float dist = Hypot(target.X - u.X, target.Z - u.Z);

            // Demon Akuryo 1-time 0.72s possession dive initiation within 4.8m!
            if (CanAkuryoPossess(u, target) && dist <= 4.8f)
            {
                StartAkuryoPossessionDive(u, target);
                return;
            }

            // Shinobi / Iga Jonin Smoke Dash gap closer
            if ((u.Kind == UnitKind.Shinobi || u.Kind == UnitKind.IgaJonin) && u.SmokeDashCooldown <= 0f && dist > 6.5f && dist < 13.5f)
            {
                float cd = Players[u.Team].Civ == CivId.Iga ? 7.8f : 12.0f;
                u.SmokeDashCooldown = cd;
                float dx = (target.X - u.X) / dist;
                float dz = (target.Z - u.Z) / dist;
                float nx = Math.Clamp(u.X + dx * 4.5f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                float nz = Math.Clamp(u.Z + dz * 4.5f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                if (Nav.IsWorldWalkable(nx, nz)) { u.X = nx; u.Z = nz; }
                EmitEvent(SimEventType.SmokeDash, u.Team, u.X, u.Y + 0.6f, u.Z, u.Id);
            }

            // Daimyo War Cry buff pulse when engaging
            if (u.Kind == UnitKind.Daimyo && u.WarCryCooldown <= 0f && dist <= 7.0f)
            {
                u.WarCryCooldown = 24f;
                _spatial.QueryRadius(u.X, u.Z, 12f, Units, _spatialScratch);
                int unitCount = Units.Count;
                for (int k = 0; k < _spatialScratch.Count; k++)
                {
                    int idx = _spatialScratch[k];
                    if ((uint)idx >= (uint)unitCount) continue;
                    var ally = Units[idx];
                    if (ally.Team == u.Team && ally.Hp > 0f) ally.BuffTimer = MathF.Max(ally.BuffTimer, 8f);
                }
                EmitEvent(SimEventType.WarCry, u.Team, u.X, u.Y + 1.5f, u.Z, u.Id);
            }

            // Give melee fighters comfortable crowd-reach padding so separation forces in dense
            // Samurai/Cavalry brawls never hold them 0.1m outside strike range!
            float meleeEngagePad = IsMeleeOnlyAttacker(u.Kind) ? (u.Radius + 0.45f) : 0f;
            float range = GetEffectiveUnitRange(u) + target.Radius + meleeEngagePad;
            if (dist <= range && dist >= stats.MinRange)
            {
                u.Vx = 0f; u.Vz = 0f;
                u.Rotation = MathF.Atan2(target.X - u.X, target.Z - u.Z);
                if (u.AttackCooldown <= 0f)
                    StartAttackWindup(u, stats, target.Id, PendingTargetType.Unit);
                else if (u.AnimState != UnitAnimState.Attack && u.AnimState != UnitAnimState.Attack2)
                    u.AnimState = IsUnitFlying(u) ? UnitAnimState.Fly : UnitAnimState.Idle;
            }
            else if (u.Stance != Stance.StandGround)
            {
                if (u.Waypoints.Count == 0 || (Tick + u.Id) % 10 == 0)
                    AssignUnitPath(u, target.X, target.Z, false);
                MoveAlongWaypoints(u, stats, dt);
            }
        }

        private void ProcessAttackBuildingOrder(UnitEntity u, UnitStats stats, float dt)
        {
            if (SunmoPeaceTimer > 0f || !_buildingById.TryGetValue(u.Order.TargetId, out var b) ||
                b.Hp <= 0f || !AreTeamsHostile(u.Team, b.Team))
            {
                u.IsAutoAcquireOrder = false;
                if (!TryAdvanceQueuedOrder(u))
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            float dist = Hypot(b.X - u.X, b.Z - u.Z);
            float range = GetEffectiveUnitRange(u) + b.Radius;
            if (dist <= range)
            {
                u.Vx = 0f; u.Vz = 0f;
                u.Rotation = MathF.Atan2(b.X - u.X, b.Z - u.Z);
                if (u.AttackCooldown <= 0f)
                    StartAttackWindup(u, stats, b.Id, PendingTargetType.Building);
            }
            else if (u.Stance != Stance.StandGround)
            {
                if (u.Waypoints.Count == 0) AssignUnitPath(u, b.X, b.Z, false);
                MoveAlongWaypoints(u, stats, dt);
            }
        }

        private void ProcessAttackAnimalOrder(UnitEntity u, UnitStats stats, float dt)
        {
            if (!_animalById.TryGetValue(u.Order.TargetId, out var a) || a.Dead || a.IsSacred)
            {
                u.IsAutoAcquireOrder = false;
                if (!TryAdvanceQueuedOrder(u))
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            if (u.IsAutoAcquireOrder && u.HasGuardPos && u.Stance != Stance.StandGround)
            {
                float leash = u.Stance == Stance.Defensive ? 10f : 15f;
                if (Hypot(u.X - u.GuardPos.X, u.Z - u.GuardPos.Z) > leash)
                {
                    CancelPendingAttack(u);
                    u.IsAutoAcquireOrder = false;
                    u.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = u.GuardPos, TargetId = -1 };
                    AssignUnitPath(u, u.GuardPos.X, u.GuardPos.Z, false);
                    return;
                }
            }
            float dist = Hypot(a.X - u.X, a.Z - u.Z);
            float range = GetEffectiveUnitRange(u) + a.Radius;
            if (dist <= range)
            {
                u.Vx = 0f; u.Vz = 0f;
                u.Rotation = MathF.Atan2(a.X - u.X, a.Z - u.Z);
                if (!a.IsHostile && !a.IsSacred)
                {
                    u.GatherTimer += dt;
                    if (u.GatherTimer >= 0.95f)
                    {
                        u.GatherTimer -= 0.95f;
                        EmitEvent(SimEventType.ButcherGather, u.Team, a.X, a.Y + 0.6f, a.Z, u.Id, EnumCodec.ToKey(a.Kind));
                    }
                }
                if (u.AttackCooldown <= 0f)
                    StartAttackWindup(u, stats, a.Id, PendingTargetType.Animal);
            }
            else if (u.Stance != Stance.StandGround)
            {
                if (u.Waypoints.Count == 0 || (Tick + u.Id) % 10 == 0)
                    AssignUnitPath(u, a.X, a.Z, false);
                MoveAlongWaypoints(u, stats, dt);
            }
        }

        private void ProcessGatherOrder(UnitEntity u, UnitStats stats, float dt)
        {
            float carryCap = stats.CarryCapacity;
            foreach (var tid in Players[u.Team].ResearchedTechs)
                carryCap += GameData.GetTech(tid).Effects.VillagerCarryBonus;

            // Check Farm gathering first (finite rice field!)
            if (_buildingById.TryGetValue(u.Order.TargetId, out var farm) && farm.Kind == BuildingKind.Farm)
            {
                if (farm.Hp <= 0f || !farm.IsConstructed || farm.FoodRemaining <= 0.05f)
                {
                    if (farm.Hp > 0f && farm.IsConstructed && farm.FoodRemaining <= 0.05f)
                    {
                        farm.FoodRemaining = 0f;
                        farm.Hp = 0f;
                        farm.Selected = false;
                        _navDirty = true;
                        EmitEvent(SimEventType.BuildingDestroyed, farm.Team, farm.X, farm.Y, farm.Z, farm.Id, "farm_depleted");
                    }
                    if (u.HasCarryKind && u.CarryAmount > 0.05f) SendToDropoff(u);
                    else ReassignVillagerAfterFarmDepleted(u, farm.Id);
                    return;
                }

                float dist = Hypot(farm.X - u.X, farm.Z - u.Z);
                if (dist > farm.Radius + 1.1f)
                {
                    if (u.Waypoints.Count == 0) AssignUnitPath(u, farm.X, farm.Z, false);
                    MoveAlongWaypoints(u, stats, dt);
                    return;
                }
                u.Vx = 0f; u.Vz = 0f;
                u.AnimState = UnitAnimState.Farm;
                u.GatherTool = VillagerTool.Hoe;
                u.LastGatherNodeId = farm.Id;
                u.HasTargetGatherKind = true;
                u.TargetGatherKind = ResourceKind.Food;
                float rate = ComputeGatherRate(u.Team, ResourceKind.Food, true);
                u.HasCarryKind = true;
                u.CarryKind = ResourceKind.Food;
                float taken = MathF.Min(farm.FoodRemaining, MathF.Min(rate * dt, MathF.Max(0f, carryCap - u.CarryAmount)));
                u.CarryAmount += taken;
                farm.FoodRemaining = MathF.Max(0f, farm.FoodRemaining - taken);
                bool depleted = farm.FoodRemaining <= 0.05f;
                if (depleted)
                {
                    farm.FoodRemaining = 0f;
                    farm.Hp = 0f;
                    farm.Selected = false;
                    _navDirty = true;
                    EmitEvent(SimEventType.BuildingDestroyed, farm.Team, farm.X, farm.Y, farm.Z, farm.Id, "farm_depleted");
                }
                if (u.CarryAmount >= carryCap - 0.05f || (depleted && u.CarryAmount > 0.05f))
                {
                    EmitEvent(SimEventType.FarmGather, u.Team, u.X, u.Y + 0.6f, u.Z, u.Id);
                    SendToDropoff(u);
                }
                else if (depleted)
                {
                    ReassignVillagerAfterFarmDepleted(u, farm.Id);
                }
                return;
            }

            // Regular resource node
            if (!_resourceById.TryGetValue(u.Order.TargetId, out var node) || node.Depleted || node.Amount <= 0f)
            {
                if (TryAdvanceQueuedOrder(u)) return;
                if (u.HasTargetGatherKind && u.TargetGatherKind == ResourceKind.Food)
                {
                    ReassignVillagerAfterFarmDepleted(u, u.Order.TargetId);
                    return;
                }
                var next = FindNearestResourceNode(u.X, u.Z, u.HasTargetGatherKind ? u.TargetGatherKind : ResourceKind.Wood, false);
                if (next != null) AssignGatherNode(u, next);
                else u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }

            float dNode = Hypot(node.X - u.X, node.Z - u.Z);
            if (dNode > node.Radius + u.Radius + 1.0f)
            {
                if (u.Waypoints.Count == 0) AssignUnitPath(u, node.X, node.Z, false);
                MoveAlongWaypoints(u, stats, dt);
                return;
            }

            u.Vx = 0f; u.Vz = 0f;
            u.Rotation = MathF.Atan2(node.X - u.X, node.Z - u.Z);
            u.HasCarryKind = true;
            u.CarryKind = node.ResourceKind;

            if (node.ResourceKind == ResourceKind.Wood) { u.AnimState = UnitAnimState.Chop; u.GatherTool = VillagerTool.Axe; }
            else if (node.ResourceKind == ResourceKind.Food) { u.AnimState = UnitAnimState.Forage; u.GatherTool = VillagerTool.Basket; }
            else { u.AnimState = UnitAnimState.Mine; u.GatherTool = VillagerTool.Pick; }

            float gatherRate = ComputeGatherRate(u.Team, node.ResourceKind, false);
            float amount = MathF.Min(node.Amount, MathF.Min(gatherRate * dt, MathF.Max(0f, carryCap - u.CarryAmount)));
            node.Amount -= amount;
            u.CarryAmount += amount;
            u.GatherTimer += dt;
            if (u.GatherTimer >= 1.2f)
            {
                u.GatherTimer = 0f;
                var evType = node.ResourceKind == ResourceKind.Wood ? SimEventType.WoodChop
                    : node.ResourceKind == ResourceKind.Food ? SimEventType.ForageGather : SimEventType.MineHit;
                EmitEvent(evType, u.Team, node.X, node.Y + 0.8f, node.Z, u.Id);
            }

            if (node.Amount <= 0.05f)
            {
                node.Amount = 0f;
                node.Depleted = true;
                _navDirty = true;
                if (IsTreeKind(node.Kind))
                    EmitEvent(SimEventType.TreeFell, u.Team, node.X, node.Y, node.Z, node.Id);
            }

            if (u.CarryAmount >= carryCap - 0.05f || node.Depleted)
                SendToDropoff(u);
        }

        private void SendToDropoff(UnitEntity u)
        {
            var drop = FindNearestDropoff(u.Team, u.CarryKind, u.X, u.Z);
            if (drop == null) { u.Order = new UnitOrder { Kind = OrderKind.Idle }; return; }
            u.Order = new UnitOrder { Kind = OrderKind.ReturnResource, TargetId = drop.Id, HasTargetPos = true, TargetPos = new Vec2(drop.X, drop.Z) };
            AssignUnitPath(u, drop.X, drop.Z, false);
        }

        private void ProcessReturnResourceOrder(UnitEntity u, UnitStats stats, float dt)
        {
            if (!_buildingById.TryGetValue(u.Order.TargetId, out var drop) || drop.Hp <= 0f || !drop.IsConstructed)
            {
                SendToDropoff(u);
                return;
            }
            float dist = Hypot(drop.X - u.X, drop.Z - u.Z);
            if (dist > drop.Radius + u.Radius + 1.55f)
            {
                if (u.Waypoints.Count == 0) AssignUnitPath(u, drop.X, drop.Z, false);
                MoveAlongWaypoints(u, stats, dt);
                u.AnimState = UnitAnimState.Carry;
                return;
            }

            if (u.HasCarryKind && u.CarryAmount > 0f)
            {
                var p = Players[u.Team];
                p.Resources.Add(u.CarryKind, u.CarryAmount);
                p.Stats.ResourcesGathered.Add(u.CarryKind, u.CarryAmount);
                EmitEvent(SimEventType.ResourceDropoff, u.Team, drop.X, drop.Y + 1.2f, drop.Z, u.Id, $"{EnumCodec.ToKey(u.CarryKind)}:{MathF.Round(u.CarryAmount)}");
                u.CarryAmount = 0f;
            }

            // If player Shift-queued a building/move/order while gathering, cleanly transition right after drop-off!
            if (u.QueuedOrders.Count > 0 && TryAdvanceQueuedOrder(u))
                return;

            // Resume gathering previous or nearest node of same resource kind
            if (u.LastGatherNodeId >= 0)
            {
                if (_buildingById.TryGetValue(u.LastGatherNodeId, out var farm) &&
                    farm.Kind == BuildingKind.Farm && farm.Hp > 0f && farm.IsConstructed && farm.FoodRemaining > 0.05f)
                {
                    u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = farm.Id, HasTargetPos = true, TargetPos = new Vec2(farm.X, farm.Z) };
                    AssignUnitPath(u, farm.X, farm.Z, false);
                    return;
                }
                if (_resourceById.TryGetValue(u.LastGatherNodeId, out var node) && !node.Depleted && node.Amount > 0f)
                {
                    AssignGatherNode(u, node);
                    return;
                }
            }

            var desiredKind = u.HasTargetGatherKind ? u.TargetGatherKind : u.CarryKind;
            if (desiredKind == ResourceKind.Food)
            {
                ReassignVillagerAfterFarmDepleted(u, u.LastGatherNodeId);
                return;
            }

            var next = FindNearestResourceNode(u.X, u.Z, desiredKind, false);
            if (next != null) AssignGatherNode(u, next);
            else u.Order = new UnitOrder { Kind = OrderKind.Idle };
        }

        private void ReassignVillagerAfterFarmDepleted(UnitEntity u, int excludedFarmId)
        {
            if (TryAdvanceQueuedOrder(u)) return;

            BuildingEntity? bestFreeFarm = null;
            float bestFreeDist = float.PositiveInfinity;
            BuildingEntity? bestAnyFarm = null;
            float bestAnyDist = float.PositiveInfinity;

            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Id == excludedFarmId || b.Team != u.Team || b.Kind != BuildingKind.Farm ||
                    b.Hp <= 0f || !b.IsConstructed || b.FoodRemaining <= 0.05f)
                    continue;
                float d = Hypot(b.X - u.X, b.Z - u.Z);
                if (d < bestAnyDist) { bestAnyDist = d; bestAnyFarm = b; }

                bool occupied = false;
                for (int ui = 0; ui < Units.Count; ui++)
                {
                    var o = Units[ui];
                    if (o.Id == u.Id || o.Team != u.Team || o.Hp <= 0f) continue;
                    if (o.Order.Kind == OrderKind.Gather && o.Order.TargetId == b.Id) { occupied = true; break; }
                    if (o.Order.Kind == OrderKind.ReturnResource && o.LastGatherNodeId == b.Id) { occupied = true; break; }
                }
                if (!occupied && d < bestFreeDist) { bestFreeDist = d; bestFreeFarm = b; }
            }

            var chosenFarm = bestFreeFarm ?? bestAnyFarm;
            if (chosenFarm != null)
            {
                u.LastGatherNodeId = chosenFarm.Id;
                u.HasTargetGatherKind = true;
                u.TargetGatherKind = ResourceKind.Food;
                u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = chosenFarm.Id, HasTargetPos = true, TargetPos = new Vec2(chosenFarm.X, chosenFarm.Z) };
                AssignUnitPath(u, chosenFarm.X, chosenFarm.Z, false);
                return;
            }

            var nextFood = FindNearestResourceNode(u.X, u.Z, ResourceKind.Food, false);
            if (nextFood != null) AssignGatherNode(u, nextFood);
            else u.Order = new UnitOrder { Kind = OrderKind.Idle };
        }

        private void ProcessBuildRepairOrder(UnitEntity u, UnitStats stats, float dt)
        {
            if (!_buildingById.TryGetValue(u.Order.TargetId, out var b) || b.Hp <= 0f)
            {
                if (!TryAdvanceQueuedOrder(u))
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            if (b.IsConstructed && b.Hp >= b.MaxHp)
            {
                if (!TryAdvanceQueuedOrder(u))
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }

            float dist = Hypot(b.X - u.X, b.Z - u.Z);
            if (dist > b.Radius + u.Radius + 1.55f)
            {
                if (u.Waypoints.Count == 0) AssignUnitPath(u, b.X, b.Z, false);
                MoveAlongWaypoints(u, stats, dt);
                return;
            }

            u.Vx = 0f; u.Vz = 0f;
            u.Rotation = MathF.Atan2(b.X - u.X, b.Z - u.Z);
            u.AnimState = UnitAnimState.Build;
            u.GatherTool = VillagerTool.Hammer;
            u.GatherTimer += dt;
            if (u.GatherTimer >= 0.95f)
            {
                u.GatherTimer -= 0.95f;
                EmitEvent(SimEventType.BuildHammer, u.Team, b.X, b.Y + 0.9f, b.Z, b.Id, EnumCodec.ToKey(b.Kind));
            }

            var bStats = GameData.GetBuilding(b.Kind);
            if (!b.IsConstructed)
            {
                float progInc = dt / MathF.Max(2f, bStats.BuildTime);
                b.BuildProgress = MathF.Min(1f, b.BuildProgress + progInc);
                b.Hp = MathF.Min(b.MaxHp, b.Hp + b.MaxHp * progInc);
                if (b.BuildProgress >= 1f)
                {
                    b.IsConstructed = true;
                    b.Hp = b.MaxHp;
                    Players[b.Team].Stats.BuildingsBuilt++;
                    RecomputePopulation(b.Team);
                    EmitEvent(SimEventType.BuildingComplete, b.Team, b.X, b.Y + 1.5f, b.Z, b.Id, EnumCodec.ToKey(b.Kind));
                    if (TryAdvanceQueuedOrder(u))
                        return;
                    if (b.Kind == BuildingKind.Farm)
                    {
                        u.LastGatherNodeId = b.Id;
                        u.HasTargetGatherKind = true;
                        u.TargetGatherKind = ResourceKind.Food;
                        u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = b.Id, HasTargetPos = true, TargetPos = new Vec2(b.X, b.Z) };
                        return;
                    }
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                }
            }
            else
            {
                b.Hp = MathF.Min(b.MaxHp, b.Hp + 28f * dt);
                if (b.Hp >= b.MaxHp)
                {
                    if (!TryAdvanceQueuedOrder(u))
                        u.Order = new UnitOrder { Kind = OrderKind.Idle };
                }
            }
        }

        private void ProcessGarrisonOrder(UnitEntity u, UnitStats stats, float dt)
        {
            if (!_buildingById.TryGetValue(u.Order.TargetId, out var b) || b.Hp <= 0f || !b.IsConstructed)
            {
                if (!TryAdvanceQueuedOrder(u))
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            var bStats = GameData.GetBuilding(b.Kind);
            if (b.GarrisonedUnitIds.Count >= bStats.GarrisonCap)
            {
                if (!TryAdvanceQueuedOrder(u))
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            float dist = Hypot(b.X - u.X, b.Z - u.Z);
            if (dist <= b.Radius + u.Radius + 1.35f)
            {
                u.GarrisonedInId = b.Id;
                b.GarrisonedUnitIds.Add(u.Id);
                u.Selected = false;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            if (u.Waypoints.Count == 0) AssignUnitPath(u, b.X, b.Z, false);
            MoveAlongWaypoints(u, stats, dt);
        }

        private bool MoveAlongWaypoints(UnitEntity u, UnitStats stats, float dt)
        {
            if (u.Waypoints.Count == 0) return false;
            var wp = u.Waypoints[0];
            float dx = wp.X - u.X;
            float dz = wp.Z - u.Z;
            float dist = Hypot(dx, dz);

            // Smooth corner-cutting across intermediate grid waypoints (< 0.85m), precise final arrival (< 0.65m)
            while (u.Waypoints.Count > 1 && dist < 0.85f)
            {
                u.Waypoints.RemoveAt(0);
                wp = u.Waypoints[0];
                dx = wp.X - u.X;
                dz = wp.Z - u.Z;
                dist = Hypot(dx, dz);
            }
            if (u.Waypoints.Count == 1 && dist < 0.65f)
            {
                u.Waypoints.RemoveAt(0);
                u.Vx = 0f; u.Vz = 0f;
                return false;
            }

            float spd = GetEffectiveUnitSpeed(u, stats);
            float dirX = dist > 1e-4f ? dx / dist : 0f;
            float dirZ = dist > 1e-4f ? dz / dist : 0f;

            var sep = IsUnitFlying(u) ? default : _spatial.ComputeSeparationVelocity(u, Units, 2.4f);
            float sepScale = (u.Order.Kind == OrderKind.AttackUnit && IsMeleeOnlyAttacker(u.Kind)) ? 0.18f : 0.32f;
            float vx = dirX * spd + sep.X * sepScale;
            float vz = dirZ * spd + sep.Z * sepScale;

            float prevX = u.X;
            float prevZ = u.Z;
            float nx = Math.Clamp(u.X + vx * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            float nz = Math.Clamp(u.Z + vz * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);

            // Tangential perimeter slide: if candidate step enters a solid building's perimeter,
            // deflect smoothly along the tangent around that building toward the waypoint!
            if (!IsUnitFlying(u))
            {
                int skipGarrisonId = u.Order.Kind == OrderKind.Garrison ? u.Order.TargetId : -1;
                for (int bi = 0; bi < Buildings.Count; bi++)
                {
                    var b = Buildings[bi];
                    if (b.Hp <= 0f || b.Id == skipGarrisonId || b.Kind == BuildingKind.Farm) continue;
                    if (b.Kind == BuildingKind.Gate && b.IsConstructed && !b.GateLocked) continue;

                    float minDist = b.Radius + u.Radius + 0.25f;
                    float cdx = nx - b.X;
                    float cdz = nz - b.Z;
                    if (cdx * cdx + cdz * cdz >= minDist * minDist) continue;

                    float rdx = u.X - b.X;
                    float rdz = u.Z - b.Z;
                    float rLen = Hypot(rdx, rdz);
                    float rnX = rLen > 1e-4f ? rdx / rLen : 1f;
                    float rnZ = rLen > 1e-4f ? rdz / rLen : 0f;

                    // Choose the tangent (-rnZ, rnX) or (rnZ, -rnX) best aligned with desired travel direction
                    float t1X = -rnZ, t1Z = rnX;
                    float dot1 = t1X * dirX + t1Z * dirZ;
                    float tanX = dot1 >= 0f ? t1X : -t1X;
                    float tanZ = dot1 >= 0f ? t1Z : -t1Z;

                    vx = tanX * spd + rnX * (spd * 0.25f);
                    vz = tanZ * spd + rnZ * (spd * 0.25f);
                    nx = Math.Clamp(u.X + vx * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    nz = Math.Clamp(u.Z + vz * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    break;
                }
            }

            if (IsUnitFlying(u) || Nav.IsWorldWalkable(nx, nz))
            {
                u.X = nx; u.Z = nz;
            }
            else if (Nav.IsWorldWalkable(nx, u.Z))
            {
                u.X = nx;
            }
            else if (Nav.IsWorldWalkable(u.X, nz))
            {
                u.Z = nz;
            }
            else if (!Nav.IsWorldWalkable(u.X, u.Z) && !Map.IsWater(nx, nz) && IsSpotClearOfSolidBuildings(nx, nz, u.Radius + 0.22f))
            {
                // Anti-trap escape: if unit is currently standing on a blocked nav cell margin (outside solid buildings),
                // allow stepping cleanly out toward its walkable A* waypoint instead of freezing in place!
                u.X = nx; u.Z = nz;
            }

            // Solid building push-out collision: no villager or soldier may ever clip into a house or wall!
            ResolveSolidBuildingCollision(u);

            float invDt = dt > 1e-4f ? 1f / dt : 0f;
            float actVx = (u.X - prevX) * invDt;
            float actVz = (u.Z - prevZ) * invDt;
            float actSpeed = Hypot(actVx, actVz);
            u.Vx = actVx;
            u.Vz = actVz;

            if (u.Kind == UnitKind.PeacefulPeasant || u.Kind == UnitKind.EdoiaVillager)
            {
                if (actSpeed < 0.15f)
                {
                    float stuck = (_unitStuckTimers.TryGetValue(u.Id, out float s0) ? s0 : 0f) + dt;
                    _unitStuckTimers[u.Id] = stuck;
                    if (stuck > 0.6f)
                    {
                        _unitStuckTimers[u.Id] = 0f;
                        u.Waypoints.Clear();
                        u.Vx = 0f;
                        u.Vz = 0f;
                        return false;
                    }
                }
                else
                {
                    _unitStuckTimers[u.Id] = 0f;
                }
            }
            else if (!IsUnitFlying(u))
            {
                // Stuck re-path: if any active grounded unit makes < 0.12m progress over 0.5s (< 0.24 m/s),
                // automatically re-route via A* around blocking buildings/obstacles!
                if (actSpeed < 0.24f)
                {
                    float stuck = (_unitStuckTimers.TryGetValue(u.Id, out float s0) ? s0 : 0f) + dt;
                    _unitStuckTimers[u.Id] = stuck;
                    if (stuck >= 0.5f)
                    {
                        _unitStuckTimers[u.Id] = 0f;
                        var finalGoal = u.Order.HasTargetPos ? u.Order.TargetPos : u.Waypoints[u.Waypoints.Count - 1];
                        AssignUnitPath(u, finalGoal.X, finalGoal.Z, true);
                    }
                }
                else
                {
                    _unitStuckTimers[u.Id] = 0f;
                }
            }

            if (actSpeed > 0.35f)
                u.Rotation = LerpAngle(u.Rotation, MathF.Atan2(actVx, actVz), MathF.Min(1f, dt * 8.5f));

            // Cavalry / Akazonae charge buildup while running
            if (u.Kind == UnitKind.Cavalry || u.Kind == UnitKind.TakedaAkazonae)
            {
                u.ChargeTimer += dt;
                float req = u.Kind == UnitKind.TakedaAkazonae ? 1.4f : 2.1f;
                if (u.ChargeTimer >= req) u.IsCharged = true;
            }

            if (IsUnitFlying(u))
            {
                u.AnimState = UnitAnimState.Fly;
            }
            else
            {
                bool isNonCombat =
                    u.Kind == UnitKind.Villager ||
                    u.Kind == UnitKind.PeacefulPeasant ||
                    u.Kind == UnitKind.EdoiaVillager ||
                    u.Kind == UnitKind.QuestWife ||
                    u.Kind == UnitKind.Ozutsu;

                if (!isNonCombat)
                {
                    bool isCombatOrder =
                        u.Order.Kind == OrderKind.AttackUnit ||
                        u.Order.Kind == OrderKind.AttackBuilding ||
                        u.Order.Kind == OrderKind.AttackAnimal ||
                        u.Order.Kind == OrderKind.AttackMove;
                    u.AnimState = (isCombatOrder || spd >= 3.75f) ? UnitAnimState.Run : UnitAnimState.Walk;
                }
                else if (u.Kind == UnitKind.Ozutsu)
                {
                    u.AnimState = UnitAnimState.Walk;
                }
                else
                {
                    if (u.Order.Kind == OrderKind.ReturnResource && u.CarryAmount > 0f)
                        u.AnimState = UnitAnimState.Carry;
                    else if (u.FleeTimer > 0f)
                        u.AnimState = UnitAnimState.Run;
                    else
                        u.AnimState = UnitAnimState.Walk;
                }
            }
            return true;
        }

        private float ComputeGatherRate(int team, ResourceKind kind, bool isFarm)
        {
            var p = Players[team];
            var mods = GameData.GetCiv(p.Civ).Modifiers;
            float rate = kind == ResourceKind.Food ? 1.35f : 1.15f;
            rate *= mods.GetGatherRate(kind);
            if (kind == ResourceKind.Food && !isFarm) rate *= mods.ForageGatherMultiplier;

            foreach (var tid in p.ResearchedTechs)
            {
                var ef = GameData.GetTech(tid).Effects;
                rate *= ef.AllGatherMultiplier;
                if (kind == ResourceKind.Wood) rate *= ef.WoodGatherMultiplier;
                else if (kind == ResourceKind.Food) { rate *= ef.FoodGatherMultiplier; if (isFarm) rate *= ef.FarmGatherMultiplier; }
                else if (kind == ResourceKind.Gold) rate *= ef.GoldGatherMultiplier;
                else if (kind == ResourceKind.Stone) rate *= ef.StoneGatherMultiplier;
            }
            if (!_humanTeams.Contains(team) && TeamConstants.IsPlayableTeam(team))
                rate *= StrategicAi.GetDifficultyEcoMultiplier(Config.Difficulty);
            return rate;
        }

        private float GetEffectiveUnitSpeed(UnitEntity u, UnitStats stats)
        {
            var p = Players[u.Team];
            var mods = GameData.GetCiv(p.Civ).Modifiers;
            float spd = stats.MoveSpeed;

            if (stats.HasClass(ArmorClass.Cavalry)) spd *= mods.CavalrySpeedMultiplier;
            if (stats.HasClass(ArmorClass.Infantry)) spd *= mods.InfantrySpeedMultiplier;

            foreach (var tid in p.ResearchedTechs)
            {
                var ef = GameData.GetTech(tid).Effects;
                if (u.Kind == UnitKind.Villager) spd *= ef.VillagerMoveMultiplier;
                else spd *= ef.AllCombatMoveMultiplier;
                if (stats.HasClass(ArmorClass.Cavalry)) spd *= ef.CavalryMoveMultiplier;
                if (u.Kind == UnitKind.Samurai || u.Kind == UnitKind.Cavalry || u.Kind == UnitKind.Daimyo) spd *= ef.BushidoMoveMultiplier;
                if (u.Kind == UnitKind.Shinobi || u.Kind == UnitKind.IgaJonin) spd *= ef.ShinobiMoveMultiplier;
                if (u.Kind == UnitKind.Ozutsu) spd *= ef.SiegeMoveMultiplier;
                if (stats.IsAltarHero) spd *= ef.HeroMoveMultiplier;
            }

            if (u.BuffTimer > 0f) spd *= 1.2f;
            if (u.StealthTimer > 0f) spd *= 1.2f;
            if (u.FlyingTimer > 0f && u.Kind == UnitKind.HeroShiro) spd *= 1.42f;
            if (u.SlowTimer > 0f) spd *= 0.55f;
            if (u.Kind == UnitKind.DemonJorogumo && u.JorogumoMutated) spd *= 1.12f;
            return spd;
        }

        private float GetEffectiveUnitRange(UnitEntity u)
        {
            var stats = GameData.GetUnit(u.Kind);
            float range = stats.Range;
            var p = Players[u.Team];
            var mods = GameData.GetCiv(p.Civ).Modifiers;

            if (u.Kind == UnitKind.Yumi)
            {
                if (p.Age >= 3) range += mods.ArcherRangeKamakuraBonus;
                if (p.Age >= 4) range += mods.ArcherRangeSengokuBonus;
            }
            foreach (var tid in p.ResearchedTechs)
            {
                var ef = GameData.GetTech(tid).Effects;
                if (u.Kind == UnitKind.Yumi) range += ef.RangedRangeBonus;
                if (u.Kind == UnitKind.Shinobi || u.Kind == UnitKind.IgaJonin) range += ef.ShinobiRangeBonus;
                if (stats.HasClass(ArmorClass.Gunpowder)) range += ef.GunpowderRangeBonus;
                if (u.Kind == UnitKind.Ozutsu) range += ef.SiegeRangeBonus;
            }
            return range;
        }

        // =========================================================================
        // COMBAT WINDUP & SPECIAL ATTACK RESOLUTION
        // =========================================================================

        private static float ComputeEffectiveAttackRate(UnitEntity u, UnitStats stats)
        {
            float rate = stats.AttackRate;
            if (u.BuffTimer > 0f) rate *= 0.8f;
            if (u.SolarBuffTimer > 0f) rate /= 1.4f;
            return MathF.Max(0.25f, rate);
        }

        private static void ApplyCommitAttackCooldown(UnitEntity u, UnitStats stats)
        {
            float rate = ComputeEffectiveAttackRate(u, stats);
            float postWindup = rate * (1f - Math.Clamp(stats.HitTiming, 0.10f, 0.70f));
            u.AttackCooldown = MathF.Max(0.18f, postWindup);
        }

        private void StartAttackWindup(UnitEntity u, UnitStats stats, int targetId, PendingTargetType tType)
        {
            float rate = ComputeEffectiveAttackRate(u, stats);
            // SC2 Stutter-Step: only apply a tiny 0.12s windup-cancel guard here so kiting mid-windup
            // does NOT burn the entire attack cooldown; full post-hit cooldown applies on commit in ResolvePendingAttack!
            u.AttackCooldown = MathF.Max(u.AttackCooldown, 0.12f);
            u.PendingAttackTimer = MathF.Max(0.08f, rate * stats.HitTiming);
            u.PendingAttackTargetId = targetId;
            u.PendingAttackTargetType = tType;
            u.AttackSeq++;
            u.AnimState = (u.AttackSeq % 2 == 0) ? UnitAnimState.Attack2 : UnitAnimState.Attack;
            u.AnimTime = 0f;
        }

        private static void CancelPendingAttack(UnitEntity u)
        {
            u.PendingAttackTimer = 0f;
            u.PendingAttackTargetId = -1;
            u.PendingAttackTargetType = PendingTargetType.None;
        }

        private void ResolvePendingAttack(UnitEntity u)
        {
            int targetId = u.PendingAttackTargetId;
            var targetType = u.PendingAttackTargetType;
            CancelPendingAttack(u);
            if (SunmoPeaceTimer > 0f && targetType != PendingTargetType.Animal) return;

            var stats = GameData.GetUnit(u.Kind);
            if (targetType == PendingTargetType.Animal)
            {
                if (_animalById.TryGetValue(targetId, out var animal) && !animal.Dead)
                {
                    ApplyCommitAttackCooldown(u, stats);
                    var outA = ComputeUnitAttackOutput(u, null);
                    ApplyDamageToAnimal(animal, outA.damage, u);
                }
                return;
            }

            if (targetType == PendingTargetType.Building)
            {
                if (!_buildingById.TryGetValue(targetId, out var bldg) || bldg.Hp <= 0f) return;
                ApplyCommitAttackCooldown(u, stats);
                var outB = ComputeUnitAttackOutput(u, null);
                float dmg = outB.damage + outB.bonusVsBuilding;
                if (stats.ProjectileKind != ProjectileKind.None)
                {
                    SpawnProjectile(stats.ProjectileKind, u.Team, dmg, stats.DamageType, 0f, stats.SplashRadius,
                        new Vec3(u.X, u.Y + 1.4f, u.Z), new Vec3(bldg.X, bldg.Y + 1.2f, bldg.Z),
                        bldg.Id, PendingTargetType.Building, stats.ProjectileSpeed > 0f ? stats.ProjectileSpeed : 24f,
                        GetProjectileArcHeight(stats.ProjectileKind),
                        (u.Kind == UnitKind.Yumi && Players[u.Team].Age >= 3) || u.IsDemonCopy,
                        sourceUnitId: u.Id);
                    EmitEvent(GetFireEventType(stats.ProjectileKind), u.Team, u.X, u.Y + 1.4f, u.Z, u.Id);
                }
                else
                {
                    ApplyDamageToBuilding(bldg, dmg, stats.DamageType, u.Team);
                    EmitEvent(SimEventType.MeleeHit, u.Team, bldg.X, bldg.Y + 1f, bldg.Z, u.Id, EnumCodec.ToKey(u.Kind));
                }
                return;
            }

            if (targetType != PendingTargetType.Unit) return;
            if (!_unitById.TryGetValue(targetId, out var target) || target.Hp <= 0f || target.GarrisonedInId >= 0) return;
            if (IsAirborneUnit(target) && IsMeleeOnlyAttacker(u.Kind)) return;
            if (!IsValidTeam(u.Team)) return;

            // Generous melee commit tolerance once windup finishes (prevents dense crowd separation whiffs)
            if (stats.ProjectileKind == ProjectileKind.None)
            {
                float hitRange = GetEffectiveUnitRange(u) + target.Radius + u.Radius;
                if (Hypot(target.X - u.X, target.Z - u.Z) > hitRange + 1.15f)
                    return;
            }

            ApplyCommitAttackCooldown(u, stats);
            var outU = ComputeUnitAttackOutput(u, target);
            float damage = outU.damage;

            // Shinobi / Iga Jonin shadow ambush (+65%)
            if (u.StealthTimer > 0f)
            {
                u.StealthTimer = 0f;
                damage = MathF.Round(damage * 1.65f);
                EmitEvent(SimEventType.IaidoCrit, u.Team, target.X, target.Y + 1f, target.Z, u.Id, "ambush");
            }

            if (stats.ProjectileKind != ProjectileKind.None)
            {
                int burst = Math.Max(1, stats.BurstCount);
                bool isFlaming = (u.Kind == UnitKind.Yumi &&
                    (Players[u.Team].Age >= 3 || Players[u.Team].ResearchedTechs.Contains(TechId.YumiArchery))) ||
                    u.IsDemonCopy;
                float pDmg = isFlaming ? damage + 2f : damage;
                float pBldg = isFlaming ? outU.bonusVsBuilding + 5f : outU.bonusVsBuilding;
                float rX = MathF.Cos(u.Rotation), rZ = -MathF.Sin(u.Rotation);
                float fX = MathF.Sin(u.Rotation), fZ = MathF.Cos(u.Rotation);

                for (int b = 0; b < burst; b++)
                {
                    float lat = (burst > 1 ? b - (burst - 1) * 0.5f : 0f) * 0.22f;
                    float lag = -b * 0.45f;
                    SpawnProjectile(stats.ProjectileKind, u.Team, pDmg, stats.DamageType, pBldg, stats.SplashRadius,
                        new Vec3(u.X + rX * lat + fX * lag, u.Y + 1.4f, u.Z + rZ * lat + fZ * lag),
                        new Vec3(target.X, target.Y + 0.9f, target.Z),
                        target.Id, PendingTargetType.Unit, stats.ProjectileSpeed > 0f ? stats.ProjectileSpeed : 24f,
                        GetProjectileArcHeight(stats.ProjectileKind), isFlaming,
                        effectSlow: u.Kind == UnitKind.IgaJonin ? 2.2f : 0f,
                        effectBurn: u.Kind == UnitKind.IgaJonin ? 2.6f : (u.Kind == UnitKind.KansaiDragon ? 4.0f : (isFlaming ? 4.0f : 0f)),
                        sourceUnitId: u.Id);
                }
                EmitEvent(isFlaming ? SimEventType.FireArrowFired : GetFireEventType(stats.ProjectileKind), u.Team, u.X, u.Y + 1.4f, u.Z, u.Id);

                // Mounted Shiro & Kansai Dragon simultaneous melee claw bite!
                if (u.Kind == UnitKind.HeroShiro && u.ShiroDismountedTimer <= 0f)
                {
                    UnitEntity? biteTarget = Hypot(target.X - u.X, target.Z - u.Z) <= 3.05f + target.Radius
                        ? target : FindNearestHostileUnit(u.X, u.Z, u.Team, 3.55f, 0f, false);
                    if (biteTarget != null && biteTarget.Hp > 0f)
                    {
                        float biteDmg = 20f + MathF.Floor(Math.Max(0, u.HeroLevel - 1) * 3.0f);
                        ApplyDamageToUnit(biteTarget, biteDmg, DamageType.Melee, u.Team, 0.2f, false, u.Id);
                        EmitEvent(SimEventType.MeleeHit, u.Team, biteTarget.X, biteTarget.Y + 1f, biteTarget.Z, u.Id, "dragon_claw");
                    }
                }
                return;
            }

            // Cavalry / Takeda Akazonae Charge + Ashigaru Spear Wall Brace
            if ((u.Kind == UnitKind.Cavalry || u.Kind == UnitKind.TakedaAkazonae) && u.IsCharged)
            {
                u.IsCharged = false;
                u.ChargeTimer = 0f;
                bool isAka = u.Kind == UnitKind.TakedaAkazonae;
                if (target.Kind == UnitKind.Ashigaru && !isAka)
                {
                    ApplyDamageToUnit(target, damage + 4f, stats.DamageType, u.Team, 0.25f, false, u.Id);
                    if (u.IsDemonCopy) IgniteUnit(target, 4.0f);
                    ApplyKnockback(target, u.X, u.Z, 1.5f);
                    ApplyDamageToUnit(u, 11f, DamageType.Melee, target.Team, 0.28f, false, target.Id);
                    ApplyKnockback(u, target.X, target.Z, 2.5f);
                    EmitEvent(SimEventType.ParryClash, target.Team, (u.X + target.X) * 0.5f, MathF.Max(u.Y, target.Y) + 0.9f, (u.Z + target.Z) * 0.5f, target.Id, "spear_brace");
                }
                else
                {
                    float chargeDmg = damage + (isAka ? 24f : 16f);
                    float splashRad = isAka ? 2.4f : 1.8f;
                    ApplyDamageToUnit(target, chargeDmg, stats.DamageType, u.Team, 0.32f, false, u.Id);
                    ApplyKnockback(target, u.X, u.Z, isAka ? 8.4f : 7.2f);
                    if (isAka) { target.StunTimer = MathF.Max(target.StunTimer, 1.05f); IgniteUnit(target, 4.0f); }
                    else if (u.IsDemonCopy) { IgniteUnit(target, 4.0f); }

                    float splashDmg = MathF.Max(1f, MathF.Round(chargeDmg * (isAka ? 0.45f : 0.35f)));
                    _spatial.QueryRadius(target.X, target.Z, splashRad, Units, _cleaveScratch);
                    CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                    for (int k = 0; k < _cleaveTargets.Count; k++)
                    {
                        var o = _cleaveTargets[k];
                        if (o.Id == target.Id || o.Hp <= 0f || !AreTeamsHostile(u.Team, o.Team) || IsAirborneUnit(o)) continue;
                        ApplyDamageToUnit(o, splashDmg, stats.DamageType, u.Team, 0.24f, false, u.Id);
                        ApplyKnockback(o, u.X, u.Z, isAka ? 5.6f : 4.5f);
                        if (isAka) { o.StunTimer = MathF.Max(o.StunTimer, 0.85f); IgniteUnit(o, 4.0f); }
                        else if (u.IsDemonCopy) { IgniteUnit(o, 4.0f); }
                    }
                    EmitEvent(SimEventType.ChargeImpact, u.Team, target.X, target.Y + 0.9f, target.Z, u.Id, target.Id.ToString());
                }
                return;
            }

            // Onijutsu innate fiery cleave + 3rd-hit quake
            if (u.Kind == UnitKind.HeroOnijutsu)
            {
                u.ComboCount++;
                bool isSlam = u.ComboCount % 3 == 0;
                float mainDmg = isSlam ? MathF.Round(damage * 1.45f) : damage;
                float cleaveRad = isSlam ? 3.2f : 2.1f;
                ApplyDamageToUnit(target, mainDmg, stats.DamageType, u.Team, 0.32f, false, u.Id);
                IgniteUnit(target, 4.0f);
                ApplyKnockback(target, u.X, u.Z, isSlam ? 6.8f : 3.2f);

                _spatial.QueryRadius(target.X, target.Z, cleaveRad, Units, _cleaveScratch);
                CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                for (int k = 0; k < _cleaveTargets.Count; k++)
                {
                    var o = _cleaveTargets[k];
                    if (o.Id == target.Id || o.Hp <= 0f || !AreTeamsHostile(u.Team, o.Team) || IsAirborneUnit(o)) continue;
                    ApplyDamageToUnit(o, MathF.Round(mainDmg * 0.48f), stats.DamageType, u.Team, 0.24f, false, u.Id);
                    IgniteUnit(o, 4.0f);
                    if (isSlam) ApplyKnockback(o, u.X, u.Z, 4.8f);
                }
                EmitEvent(isSlam ? SimEventType.YokaiOniSlam : SimEventType.IaidoCrit, u.Team, target.X, target.Y + 1f, target.Z, u.Id, isSlam ? "quake" : "onijutsu");
                return;
            }

            // Samurai / Hatamoto 3rd-hit Iaido Crit + 2-target cleave
            if (u.Kind == UnitKind.Samurai || u.Kind == UnitKind.TokugawaHatamoto)
            {
                u.ComboCount++;
                if (u.ComboCount % 3 == 0)
                {
                    ApplyDamageToUnit(target, MathF.Round(damage * 1.75f), stats.DamageType, u.Team, 0.32f, false, u.Id);
                    if (u.IsDemonCopy) IgniteUnit(target, 4.0f);
                    ApplyKnockback(target, u.X, u.Z, 4.6f);
                    _spatial.QueryRadius(target.X, target.Z, 2.1f, Units, _cleaveScratch);
                    CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                    float cleaveDmg = MathF.Round(damage * 0.55f);
                    int cleaved = 0;
                    for (int k = 0; k < _cleaveTargets.Count && cleaved < 2; k++)
                    {
                        var o = _cleaveTargets[k];
                        if (o.Id == target.Id || o.Hp <= 0f || !AreTeamsHostile(u.Team, o.Team) || IsAirborneUnit(o)) continue;
                        ApplyDamageToUnit(o, cleaveDmg, stats.DamageType, u.Team, 0.24f, false, u.Id);
                        if (u.IsDemonCopy) IgniteUnit(o, 4.0f);
                        ApplyKnockback(o, u.X, u.Z, 3.0f);
                        cleaved++;
                    }
                    EmitEvent(SimEventType.IaidoCrit, u.Team, target.X, target.Y + 1f, target.Z, u.Id, target.Id.ToString());
                    return;
                }
            }

            // Demon Jorogumo 5-target simultaneous impale + 6s venom poison
            if (u.Kind == UnitKind.DemonJorogumo)
            {
                u.JorogumoMutated = true;
                u.JorogumoCombatCooldown = MathF.Max(u.JorogumoCombatCooldown, 6.0f);
                _sortScratch.Clear();
                _spatial.QueryRadius(u.X, u.Z, 4.0f, Units, _cleaveScratch);
                int unitCount = Units.Count;
                for (int k = 0; k < _cleaveScratch.Count; k++)
                {
                    int idx = _cleaveScratch[k];
                    if ((uint)idx >= (uint)unitCount) continue;
                    var o = Units[idx];
                    if (o.Id == target.Id || o.Hp <= 0f || o.GarrisonedInId >= 0 || !AreTeamsHostile(u.Team, o.Team) || o.Team == TeamConstants.NeutralPeasants || IsAirborneUnit(o)) continue;
                    float d = Hypot(o.X - u.X, o.Z - u.Z);
                    if (d <= 3.6f + o.Radius * 0.35f) _sortScratch.Add((o, d));
                }
                _sortScratch.Sort((a, b) => a.dist.CompareTo(b.dist));

                void Impale(UnitEntity imp, float dmg)
                {
                    if (imp.Hp <= 0f) return;
                    ApplyDamageToUnit(imp, dmg, stats.DamageType, u.Team, 0.28f, false, u.Id);
                    if (imp.Hp > 0f && imp.InvulnerableTimer <= 0f)
                    {
                        imp.PoisonTimer = 6.0f;
                        imp.PoisonDps = 7f;
                        imp.PoisonSourceTeam = u.Team;
                        imp.PoisonTickTimer = MathF.Min(imp.PoisonTickTimer > 0f ? imp.PoisonTickTimer : 0.5f, 0.5f);
                    }
                }
                Impale(target, damage);
                for (int k = 0; k < Math.Min(4, _sortScratch.Count); k++)
                {
                    var imp = _sortScratch[k].unit;
                    Impale(imp, MathF.Max(1f, MathF.Round(ComputeUnitAttackOutput(u, imp).damage * 0.8f)));
                }
                EmitEvent(SimEventType.DemonJorogumoImpale, u.Team, target.X, target.Y + 0.9f, target.Z, u.Id);
                return;
            }

            // Demon Suuiba AoE Blood Cleave + 55% Lifesteal
            if (u.Kind == UnitKind.DemonSuuiba)
            {
                float totalDealt = 0f;
                float prevHp = target.Hp;
                ApplyDamageToUnit(target, damage, stats.DamageType, u.Team, 0.28f, false, u.Id);
                totalDealt += MathF.Max(0f, prevHp - target.Hp);

                _spatial.QueryRadius(target.X, target.Z, 3.2f, Units, _cleaveScratch);
                CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                for (int k = 0; k < _cleaveTargets.Count; k++)
                {
                    var o = _cleaveTargets[k];
                    if (o.Id == target.Id || o.Hp <= 0f || !AreTeamsHostile(u.Team, o.Team) || o.Team == TeamConstants.NeutralPeasants || IsAirborneUnit(o)) continue;
                    if (Hypot(o.X - target.X, o.Z - target.Z) <= 2.9f + o.Radius * 0.35f)
                    {
                        float pH = o.Hp;
                        ApplyDamageToUnit(o, MathF.Max(1f, MathF.Round(ComputeUnitAttackOutput(u, o).damage * 0.75f)), stats.DamageType, u.Team, 0.24f, false, u.Id);
                        totalDealt += MathF.Max(0f, pH - o.Hp);
                    }
                }
                if (totalDealt > 0f) u.Hp = MathF.Min(u.MaxHp, u.Hp + MathF.Round(totalDealt * 0.55f));
                EmitEvent(SimEventType.DemonSuuibaBloodNova, u.Team, target.X, target.Y + 0.9f, target.Z, u.Id);
                return;
            }

            // Standard melee hit
            ApplyDamageToUnit(target, damage, stats.DamageType, u.Team, 0.22f, false, u.Id);
            if (u.IsDemonCopy) IgniteUnit(target, 4.0f);
            EmitEvent(SimEventType.MeleeHit, u.Team, target.X, target.Y + 0.9f, target.Z, u.Id, EnumCodec.ToKey(u.Kind));
        }

        private bool IsDemonUnit(UnitEntity u) => GameData.GetUnit(u.Kind).HasClass(ArmorClass.Demon) || u.IsDemonCopy;

        private bool HasDaimyoAura(UnitEntity unit)
        {
            _spatial.QueryRadius(unit.X, unit.Z, 12.0f, Units, _daimyoAuraScratch);
            int unitCount = Units.Count;
            for (int k = 0; k < _daimyoAuraScratch.Count; k++)
            {
                int idx = _daimyoAuraScratch[k];
                if ((uint)idx >= (uint)unitCount) continue;
                var a = Units[idx];
                if (a.Team == unit.Team && a.Kind == UnitKind.Daimyo && a.Hp > 0f) return true;
            }
            return false;
        }

        private (float damage, float bonusVsBuilding) ComputeUnitAttackOutput(UnitEntity attacker, UnitEntity? target)
        {
            var stats = GameData.GetUnit(attacker.Kind);
            if (!IsValidTeam(attacker.Team)) return (stats.Attack, stats.BonusVs[(int)BonusTarget.Building]);
            var player = Players[attacker.Team];
            float atk = stats.Attack;
            float bonusVsBuilding = stats.BonusVs[(int)BonusTarget.Building];

            if (stats.HasClass(ArmorClass.Gunpowder))
                atk = MathF.Round(atk * GameData.GetCiv(player.Civ).Modifiers.GunpowderAttackMultiplier);
            if (stats.IsAltarHero && attacker.HeroLevel > 1)
                atk += (attacker.HeroLevel - 1) * (attacker.Kind == UnitKind.HeroShiro ? 10f : 5f);

            foreach (var tid in player.ResearchedTechs)
            {
                var ef = GameData.GetTech(tid).Effects;
                if (attacker.Kind != UnitKind.Villager && stats.ProjectileKind == ProjectileKind.None &&
                    (stats.DamageType == DamageType.Melee || stats.DamageType == DamageType.Spirit))
                    atk += ef.MeleeAttackBonus;
                if (attacker.Kind == UnitKind.Ashigaru) atk += ef.AshigaruAttackBonus;
                if (attacker.Kind == UnitKind.Sohei || attacker.Kind == UnitKind.UesugiYamabushi) atk += ef.SoheiAttackBonus;
                if (attacker.Kind == UnitKind.Cavalry || attacker.Kind == UnitKind.TakedaAkazonae) atk += ef.CavalryAttackBonus;
                if (attacker.Kind == UnitKind.Samurai || attacker.Kind == UnitKind.Cavalry || attacker.Kind == UnitKind.Daimyo) atk += ef.BushidoAttackBonus;
                if (attacker.Kind == UnitKind.Yumi) { atk += ef.RangedAttackBonus; bonusVsBuilding += ef.RangedBuildingBonus; }
                if (attacker.Kind == UnitKind.Shinobi || attacker.Kind == UnitKind.IgaJonin) atk += ef.ShinobiAttackBonus;
                if (stats.HasClass(ArmorClass.Gunpowder)) atk += ef.GunpowderAttackBonus;
                if (attacker.Kind == UnitKind.Ozutsu) atk += ef.SiegeAttackBonus;
                if (stats.IsAltarHero && ef.HeroAttackMultiplier != 1f) atk = MathF.Round(atk * ef.HeroAttackMultiplier);
            }

            if (HasDaimyoAura(attacker)) atk = MathF.Round(atk * 1.2f);
            if (attacker.SolarBuffTimer > 0f) atk = MathF.Round(atk * 1.4f);

            bool isDemon = IsDemonUnit(attacker);
            if (player.Alignment >= 400f && !isDemon) atk = MathF.Round(atk * 1.20f);
            else if (isDemon)
            {
                float oniScore = MathF.Max(0f, -player.Alignment);
                if (oniScore >= 400f) atk = MathF.Round(atk * 1.35f);
                else if (oniScore >= 200f) atk = MathF.Round(atk * 1.15f);
            }
            if (attacker.CurseTimer > 0f) atk = MathF.Max(1f, MathF.Round(atk * 0.62f));

            float bonus = 0f;
            if (target != null)
            {
                var tStats = GameData.GetUnit(target.Kind);
                var ac = tStats.ArmorClasses;
                if ((ac & ArmorClass.Infantry) != 0) bonus += stats.BonusVs[(int)BonusTarget.Infantry];
                if ((ac & ArmorClass.Cavalry) != 0) bonus += stats.BonusVs[(int)BonusTarget.Cavalry];
                if ((ac & ArmorClass.Archer) != 0) bonus += stats.BonusVs[(int)BonusTarget.Archer];
                if ((ac & ArmorClass.Siege) != 0) bonus += stats.BonusVs[(int)BonusTarget.Siege];
                if ((ac & ArmorClass.Villager) != 0) bonus += stats.BonusVs[(int)BonusTarget.Villager];
                if ((ac & ArmorClass.Hero) != 0) bonus += stats.BonusVs[(int)BonusTarget.Hero];
                if ((ac & ArmorClass.Monk) != 0) bonus += stats.BonusVs[(int)BonusTarget.Monk];
                if ((ac & ArmorClass.Gunpowder) != 0) bonus += stats.BonusVs[(int)BonusTarget.Gunpowder];
                if ((ac & ArmorClass.Demon) != 0 || target.IsDemonCopy) bonus += stats.BonusVs[(int)BonusTarget.Demon];
                if (target.Kind == UnitKind.Ashigaru) bonus += stats.BonusVs[(int)BonusTarget.Ashigaru];
            }

            float totalDmg = atk + bonus;
            if (target != null && stats.HasClass(ArmorClass.Monk) && IsDemonUnit(target))
                totalDmg = MathF.Round(totalDmg * 1.45f);
            return (totalDmg, bonusVsBuilding);
        }

        private static void IgniteUnit(UnitEntity target, float duration = 4.0f)
        {
            if (target.Hp <= 0f || target.FireImmune || target.IsDemonCopy || target.InvulnerableTimer > 0f) return;
            target.BurnTimer = MathF.Max(target.BurnTimer, duration);
            if (target.BurnTickTimer <= 0f) target.BurnTickTimer = 0.5f;
        }

        private void ApplyDamageToUnit(UnitEntity target, float rawDamage, DamageType damageType, int attackerTeam, float flashDuration = 0.22f, bool isFire = false, int killerUnitId = -1)
        {
            if (target.Hp <= 0f || !IsValidTeam(target.Team)) return;
            if (target.Team == TeamConstants.NeutralEdoia || target.Team == TeamConstants.NeutralQuest || SunmoPeaceTimer > 0f) return;
            if (target.InvulnerableTimer > 0f || target.DevouredByHeroId >= 0 || target.EmergeTimer > 0f || target.AwakenDelay > 0f) return;
            if (isFire && (target.FireImmune || target.IsDemonCopy)) return;

            if (attackerTeam == TeamConstants.NeutralShumon && target.Kind == UnitKind.Villager && TeamConstants.IsPlayableTeam(target.Team))
            {
                var vp = Players[target.Team];
                vp.Resources.Food = MathF.Max(0f, vp.Resources.Food - 25f);
                vp.Resources.Gold = MathF.Max(0f, vp.Resources.Gold - 25f);
            }

            var stats = GameData.GetUnit(target.Kind);
            var targetPlayer = Players[target.Team];
            float meleeArmor = stats.MeleeArmor;
            float pierceArmor = stats.PierceArmor;

            foreach (var tid in targetPlayer.ResearchedTechs)
            {
                var ef = GameData.GetTech(tid).Effects;
                if (target.Kind == UnitKind.Villager) { meleeArmor += ef.VillagerMeleeArmorBonus; pierceArmor += ef.VillagerPierceArmorBonus; }
                if (stats.HasClass(ArmorClass.Infantry) || stats.HasClass(ArmorClass.Cavalry)) { meleeArmor += ef.InfCavMeleeArmorBonus; pierceArmor += ef.InfCavPierceArmorBonus; }
                if (stats.HasClass(ArmorClass.Cavalry)) { meleeArmor += ef.CavalryMeleeArmorBonus; pierceArmor += ef.CavalryPierceArmorBonus; }
                if (target.Kind != UnitKind.Villager) { meleeArmor += ef.AllCombatMeleeArmorBonus; pierceArmor += ef.AllCombatPierceArmorBonus; }
                if (stats.IsAltarHero) { meleeArmor += ef.HeroMeleeArmorBonus; pierceArmor += ef.HeroPierceArmorBonus; }
            }

            // Tokugawa Hatamoto protective aura (-20% damage)
            float hatamotoMit = 1.0f;
            _spatial.QueryRadius(target.X, target.Z, 6.0f, Units, _hatamotoAuraScratch);
            int unitCount = Units.Count;
            for (int k = 0; k < _hatamotoAuraScratch.Count; k++)
            {
                int idx = _hatamotoAuraScratch[k];
                if ((uint)idx >= (uint)unitCount) continue;
                var h = Units[idx];
                if (h.Team == target.Team && h.Kind == UnitKind.TokugawaHatamoto && h.Hp > 0f) { hatamotoMit = 0.8f; break; }
            }

            float heroArmorBonus = stats.IsAltarHero && target.HeroLevel > 1 ? MathF.Floor((target.HeroLevel - 1) * 0.6f) : 0f;
            float armor = damageType switch
            {
                DamageType.Melee => meleeArmor + heroArmorBonus,
                DamageType.Pierce => pierceArmor + heroArmorBonus,
                DamageType.Gunpowder => MathF.Floor((pierceArmor + heroArmorBonus) * 0.5f),
                _ => 0f,
            };

            float finalDmg = MathF.Max(1f, MathF.Round((rawDamage - armor) * hatamotoMit));
            target.Hp = MathF.Max(0f, target.Hp - finalDmg);
            target.HitFlashTimer = MathF.Max(target.HitFlashTimer, flashDuration);
            if (target.Hp > 0f && attackerTeam != target.Team && target.Team != TeamConstants.NeutralPeasants)
                target.HurtTimer = MathF.Max(target.HurtTimer, 3.5f);

            MaybeEmitUnderAttack(target.Team, target.X, target.Y, target.Z, target.Id);

            if (target.Hp <= 0f)
            {
                HandleUnitDeath(target, attackerTeam, killerUnitId);
                return;
            }

            // Peaceful Miyazaki villagers briefly flee if attacked
            if (target.Kind == UnitKind.PeacefulPeasant && attackerTeam != target.Team)
            {
                TriggerPeasantFlee(target, attackerTeam);
                return;
            }

            // Allow idle friendly military units to defend themselves if attacked first by NeutralShumon (bandits/nomads/shrine guardians),
            // while keeping villagers from suicidally chasing samurai or raiders!
            if (attackerTeam == TeamConstants.NeutralShumon &&
                target.Order.Kind == OrderKind.Idle &&
                TeamConstants.IsPlayableTeam(target.Team) &&
                target.Kind != UnitKind.Villager &&
                target.Kind != UnitKind.PeacefulPeasant &&
                target.Kind != UnitKind.EdoiaVillager &&
                target.Kind != UnitKind.QuestWife &&
                stats.Attack > 0f &&
                SunmoPeaceTimer <= 0f)
            {
                float retRange = MathF.Max(GetEffectiveUnitRange(target) + 4f, 12.0f);
                _spatial.QueryRadius(target.X, target.Z, retRange, Units, _retaliateScratch);
                UnitEntity? shumonAttacker = null;
                float bestDist = retRange;
                int uCount = Units.Count;
                for (int k = 0; k < _retaliateScratch.Count; k++)
                {
                    int idx = _retaliateScratch[k];
                    if ((uint)idx >= (uint)uCount) continue;
                    var cand = Units[idx];
                    if (cand.Hp <= 0f || cand.GarrisonedInId >= 0 || cand.Team != TeamConstants.NeutralShumon || cand.StealthTimer > 0f)
                        continue;
                    float d = Hypot(cand.X - target.X, cand.Z - target.Z);
                    if (d <= bestDist) { bestDist = d; shumonAttacker = cand; }
                }
                if (shumonAttacker != null)
                {
                    if (!target.HasGuardPos)
                    {
                        target.GuardPos = new Vec2(target.X, target.Z);
                        target.HasGuardPos = true;
                    }
                    target.IsAutoAcquireOrder = true;
                    target.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = shumonAttacker.Id, HasTargetPos = true, TargetPos = new Vec2(shumonAttacker.X, shumonAttacker.Z) };
                    if (target.Stance != Stance.StandGround) AssignUnitPath(target, shumonAttacker.X, shumonAttacker.Z, false);
                }
                else
                {
                    var hostileAnimal = FindNearestHostileAnimal(target.X, target.Z, retRange);
                    if (hostileAnimal != null)
                    {
                        if (!target.HasGuardPos)
                        {
                            target.GuardPos = new Vec2(target.X, target.Z);
                            target.HasGuardPos = true;
                        }
                        target.IsAutoAcquireOrder = true;
                        target.Order = new UnitOrder { Kind = OrderKind.AttackAnimal, TargetId = hostileAnimal.Id, HasTargetPos = true, TargetPos = new Vec2(hostileAnimal.X, hostileAnimal.Z) };
                        if (target.Stance != Stance.StandGround) AssignUnitPath(target, hostileAnimal.X, hostileAnimal.Z, false);
                    }
                }
            }
        }

        private void HandleUnitDeath(UnitEntity target, int attackerTeam, int killerUnitId = -1)
        {
            int creditTeam = target.PossessedOriginalTeam >= 0 ? target.PossessedOriginalTeam : target.Team;
            if (!IsValidTeam(creditTeam)) creditTeam = 0;
            var creditPlayer = Players[creditTeam];
            var stats = GameData.GetUnit(target.Kind);

            if (target.Kind == UnitKind.PeacefulPeasant && target.Team == TeamConstants.NeutralPeasants && TeamConstants.IsPlayableTeam(attackerTeam))
            {
                AdjustAlignment(attackerTeam, -14f, "Убийство мирного жителя (+14 Они)");
                Players[attackerTeam].Resources.Food += 20f;
                Players[attackerTeam].Resources.Gold += 12f;
                EmitEvent(SimEventType.PeasantPlunder, attackerTeam, target.X, target.Y + 1.1f, target.Z, target.Id);
            }
            else if (target.Kind == UnitKind.Villager && TeamConstants.IsPlayableTeam(attackerTeam) && attackerTeam != creditTeam)
            {
                AdjustAlignment(attackerTeam, -18f, "Убийство крестьянина (+18 Они)");
            }

            CancelPendingAttack(target);
            target.QueuedOrders.Clear();
            _unitStuckTimers.Remove(target.Id);
            target.GatherTool = VillagerTool.None;
            target.AnimState = UnitAnimState.Death;
            target.DeathTimer = 0f;
            target.Vx = 0f; target.Vz = 0f; target.KnockVx = 0f; target.KnockVz = 0f;
            target.IsCharged = false; target.Selected = false;

            // 1a. Release victim if a diving Akuryo died mid-possession
            if (target.PossessingTargetId >= 0)
            {
                if (_unitById.TryGetValue(target.PossessingTargetId, out var possVic) && possVic.BeingPossessedById == target.Id)
                    possVic.BeingPossessedById = -1;
                target.PossessingTargetId = -1;
                target.PossessProgress = 0f;
            }

            // 1b. Akuryo emergence from dying possessed host
            if (target.PossessedByTeam >= 0)
            {
                int spTeam = target.PossessedByTeam;
                float spHp = MathF.Min(GameData.GetUnit(UnitKind.DemonAkuryo).Hp, MathF.Max(85f, target.PossessedSpiritHp));
                target.PossessedByTeam = -1;
                target.PossessedOriginalTeam = -1;
                target.PossessedTimer = 0f;
                float ex = Math.Clamp(target.X, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                float ez = Math.Clamp(target.Z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                var emerged = SpawnUnitEntity(spTeam, UnitKind.DemonAkuryo, ex, ez, target.Rotation);
                emerged.Hp = spHp;
                emerged.PossessionUsed = true;
                RecomputePopulation(spTeam);
                EmitEvent(SimEventType.DemonPossessEmerge, spTeam, emerged.X, emerged.Y + 0.9f, emerged.Z, emerged.Id);
            }

            // 2. Ondeko death releases dancing victims
            if (target.Kind == UnitKind.DemonOndeko)
            {
                for (int i = 0; i < Units.Count; i++)
                {
                    if (Units[i].DanceDrainedById == target.Id)
                    {
                        Units[i].DanceDrainedById = -1;
                        Units[i].DanceTranceTimer = 0f;
                    }
                }
            }

            // 3. 0.5-second Demon Feast after EVERY mortal kill (ALL Demons: Jorogumo, Akuryo, Ondeko, Suuiba, Onijutsu, Demon Copies)
            if (!IsDemonUnit(target))
            {
                UnitEntity? demonKiller = null;
                if (killerUnitId >= 0 && _unitById.TryGetValue(killerUnitId, out var k) &&
                    k.Hp > 0f && k.GarrisonedInId < 0 && IsDemonUnit(k))
                {
                    demonKiller = k;
                }
                else
                {
                    _spatial.QueryRadius(target.X, target.Z, 3.8f, Units, _deathFeastScratch);
                    float bestD = 3.8f;
                    int unitCount = Units.Count;
                    for (int idx = 0; idx < _deathFeastScratch.Count; idx++)
                    {
                        int uIdx = _deathFeastScratch[idx];
                        if ((uint)uIdx >= (uint)unitCount) continue;
                        var d = Units[uIdx];
                        if (d.Hp <= 0f || d.GarrisonedInId >= 0 || d.Team != attackerTeam || !IsDemonUnit(d) || !AreTeamsHostile(d.Team, target.Team))
                            continue;
                        float dist = Hypot(d.X - target.X, d.Z - target.Z);
                        if (dist <= bestD) { bestD = dist; demonKiller = d; }
                    }
                }

                if (demonKiller != null && demonKiller.DevourVictimId < 0 && demonKiller.PossessingTargetId < 0 && demonKiller.DemonFeastTimer <= 0f)
                {
                    demonKiller.Rotation = MathF.Atan2(target.X - demonKiller.X, target.Z - demonKiller.Z);
                    demonKiller.DemonFeastTimer = 0.5f;
                    demonKiller.Hp = MathF.Min(demonKiller.MaxHp, demonKiller.Hp + 22f);
                    CancelPendingAttack(demonKiller);
                    demonKiller.Vx = 0f;
                    demonKiller.Vz = 0f;
                    demonKiller.AnimState = UnitAnimState.Eat;
                    demonKiller.AnimTime = 0f;
                    if (demonKiller.Kind == UnitKind.DemonJorogumo)
                    {
                        demonKiller.JorogumoMutated = true;
                        demonKiller.JorogumoCombatCooldown = 7.0f;
                    }
                    EmitEvent(SimEventType.DemonFeastKill, demonKiller.Team, target.X, target.Y + 0.65f, target.Z, demonKiller.Id, EnumCodec.ToKey(demonKiller.Kind));
                }
            }

            // Hero save & Shiro-Kansai fate-link
            if (stats.IsAltarHero)
            {
                creditPlayer.HasHeroSaved = true;
                creditPlayer.HeroSavedKind = target.Kind;
                creditPlayer.HeroSavedLevel = target.HeroLevel;
                creditPlayer.HeroSavedXp = target.HeroXp;
                if (target.Kind == UnitKind.HeroShiro)
                {
                    for (int i = 0; i < Units.Count; i++)
                    {
                        var dr = Units[i];
                        if (dr.Kind == UnitKind.KansaiDragon && dr.DragonOwnerHeroId == target.Id && dr.Hp > 0f)
                        {
                            dr.Hp = 0f; dr.AnimState = UnitAnimState.Death; dr.DeathTimer = 0f;
                            EmitEvent(SimEventType.UnitDied, dr.Team, dr.X, dr.Y + 1.2f, dr.Z, dr.Id);
                        }
                    }
                }
            }
            else if (target.Kind == UnitKind.KansaiDragon && target.DragonOwnerHeroId >= 0 &&
                     _unitById.TryGetValue(target.DragonOwnerHeroId, out var ownerShiro) && ownerShiro.Hp > 0f)
            {
                ownerShiro.ShiroDismountedTimer = 0f;
                EmitEvent(SimEventType.HeroDragonReunite, ownerShiro.Team, ownerShiro.X, ownerShiro.Y + 1.6f, ownerShiro.Z, ownerShiro.Id);
            }
            else if (target.Kind != UnitKind.Daimyo && target.Kind != UnitKind.TerracottaWarrior && !target.IsDemonCopy)
            {
                _fallenUnits.Add((target.Kind, creditTeam));
                if (_fallenUnits.Count > 64) _fallenUnits.RemoveAt(0);
            }

            creditPlayer.Stats.UnitsLost++;
            RecomputePopulation(creditTeam);

            if (attackerTeam != creditTeam && attackerTeam >= 0 && attackerTeam < TeamConstants.TotalTeams)
            {
                var atkPlayer = Players[attackerTeam];
                atkPlayer.Stats.EnemiesKilled++;
                var atkMods = GameData.GetCiv(atkPlayer.Civ).Modifiers;
                if (atkMods.KillGoldBounty > 0f) atkPlayer.Resources.Gold += atkMods.KillGoldBounty;
                if (stats.IsAltarHero)
                    atkPlayer.Resources.Gold += 100f * Math.Max(1, target.HeroLevel);
                if (atkMods.KillSpiritBonus > 0f) atkPlayer.Spirit = MathF.Min(atkPlayer.MaxSpirit, atkPlayer.Spirit + atkMods.KillSpiritBonus);
                float xp = stats.IsAltarHero ? 120f : (target.Kind == UnitKind.Daimyo || target.Kind == UnitKind.Ozutsu) ? 75f : 35f;
                GrantHeroXpNear(attackerTeam, target.X, target.Z, xp);
            }
            EmitEvent(SimEventType.UnitDied, creditTeam, target.X, target.Y, target.Z, target.Id);
        }

        private void ApplyKnockback(UnitEntity target, float fromX, float fromZ, float impulse)
        {
            if (target.Hp <= 0f || target.GarrisonedInId >= 0 || target.InvulnerableTimer > 0f) return;
            float scale = target.Kind == UnitKind.Ozutsu ? 0.2f : 1.0f;
            float dx = target.X - fromX, dz = target.Z - fromZ;
            float dist = Hypot(dx, dz);
            float nx = dist < 1e-4f ? 1f : dx / dist;
            float nz = dist < 1e-4f ? 0f : dz / dist;
            float vx = target.KnockVx + nx * impulse * scale;
            float vz = target.KnockVz + nz * impulse * scale;
            float mag = Hypot(vx, vz);
            if (mag > 11f) { vx *= 11f / mag; vz *= 11f / mag; }
            target.KnockVx = vx;
            target.KnockVz = vz;
        }

        private void ApplyDamageToBuilding(BuildingEntity target, float rawDamage, DamageType damageType, int attackerTeam)
        {
            if (target.Hp <= 0f || !IsValidTeam(target.Team) || target.Team == TeamConstants.NeutralEdoia || target.Team == TeamConstants.NeutralQuest || SunmoPeaceTimer > 0f)
                return;
            var stats = GameData.GetBuilding(target.Kind);
            var tp = Players[target.Team];
            float mArmor = stats.MeleeArmor, pArmor = stats.PierceArmor;
            foreach (var tid in tp.ResearchedTechs)
            {
                var ef = GameData.GetTech(tid).Effects;
                mArmor += ef.BuildingMeleeArmorBonus; pArmor += ef.BuildingPierceArmorBonus;
                if (target.Kind == BuildingKind.House) { mArmor += ef.HouseMeleeArmorBonus; pArmor += ef.HousePierceArmorBonus; }
                if (target.Kind == BuildingKind.Wall) { mArmor += ef.WallMeleeArmorBonus; pArmor += ef.WallPierceArmorBonus; }
            }
            float armor = damageType == DamageType.Melee ? mArmor : damageType == DamageType.Pierce ? pArmor : damageType == DamageType.Gunpowder ? MathF.Floor(pArmor * 0.5f) : 0f;
            target.Hp = MathF.Max(0f, target.Hp - MathF.Max(1f, rawDamage - armor));
            MaybeEmitUnderAttack(target.Team, target.X, target.Y, target.Z, target.Id);
            if (target.Hp <= 0f)
            {
                target.Selected = false;
                if (attackerTeam != target.Team && attackerTeam >= 0 && attackerTeam < TeamConstants.TotalTeams)
                    Players[attackerTeam].Stats.BuildingsRazed++;
                if (target.Team == TeamConstants.NeutralPeasants && TeamConstants.IsPlayableTeam(attackerTeam))
                {
                    AdjustAlignment(attackerTeam, -22f, "Сожжение мирного хутора (+22 Они)");
                    Players[attackerTeam].Resources.Wood += 70f;
                    Players[attackerTeam].Resources.Food += 60f;
                }
                UngarrisonAll(target.Id);
                RecomputePopulation(target.Team);
                EmitEvent(SimEventType.BuildingDestroyed, target.Team, target.X, target.Y, target.Z, target.Id, EnumCodec.ToKey(target.Kind));
            }
        }

        private void MaybeEmitUnderAttack(int team, float x, float y, float z, int entityId)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return;
            if (ElapsedSeconds - _lastUnderAttackTime[team] < 8f) return;
            _lastUnderAttackTime[team] = ElapsedSeconds;
            EmitEvent(SimEventType.UnderAttack, team, x, y, z, entityId);
        }

        // =========================================================================
        // 4 DEMONS UNIQUE MECHANICS (AKURYO, JOROGUMO, ONDEKO, SUUIBA)
        // =========================================================================

        private bool CanAkuryoPossess(UnitEntity u, UnitEntity target)
        {
            return u.Kind == UnitKind.DemonAkuryo &&
                   !u.PossessionUsed &&
                   u.PossessingTargetId < 0 &&
                   SunmoPeaceTimer <= 0f &&
                   target.Hp > 0f &&
                   target.GarrisonedInId < 0 &&
                   target.Team != u.Team &&
                   AreTeamsHostile(u.Team, target.Team) &&
                   target.Team != TeamConstants.NeutralEdoia &&
                   target.Team != TeamConstants.NeutralQuest &&
                   target.Team != TeamConstants.NeutralPeasants &&
                   target.PossessedByTeam < 0 &&
                   target.BeingPossessedById < 0 &&
                   target.DevouredByHeroId < 0 &&
                   target.InvulnerableTimer <= 0f &&
                   target.Kind != UnitKind.DemonAkuryo &&
                   target.Kind != UnitKind.Daimyo &&
                   target.Kind != UnitKind.KansaiDragon &&
                   !GameData.GetUnit(target.Kind).IsAltarHero &&
                   !IsAirborneUnit(target);
        }

        private void StartAkuryoPossessionDive(UnitEntity u, UnitEntity target)
        {
            CancelPendingAttack(u);
            CancelPendingAttack(target);
            u.PossessingTargetId = target.Id;
            u.PossessProgress = 0f;
            u.PossessStartPos = new Vec2(u.X, u.Z);
            u.Vx = 0f;
            u.Vz = 0f;
            u.Waypoints.Clear();
            u.Rotation = MathF.Atan2(target.X - u.X, target.Z - u.Z);
            u.AnimState = UnitAnimState.Attack;
            u.AnimTime = 0f;

            target.BeingPossessedById = u.Id;
            target.StunTimer = MathF.Max(target.StunTimer, 0.78f);
            target.Vx = 0f;
            target.Vz = 0f;

            EmitEvent(SimEventType.DemonPossessStart, u.Team, u.X, u.Y + 0.9f, u.Z, u.Id, target.Id.ToString());
        }

        private void UpdateAkuryoPossessionDive(UnitEntity u, float dt)
        {
            if (!_unitById.TryGetValue(u.PossessingTargetId, out var target) || target.Hp <= 0f ||
                target.GarrisonedInId >= 0 || target.DevouredByHeroId >= 0 || SunmoPeaceTimer > 0f)
            {
                if (target != null && target.BeingPossessedById == u.Id) target.BeingPossessedById = -1;
                u.PossessingTargetId = -1;
                u.PossessProgress = 0f;
                u.IsAutoAcquireOrder = false;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                u.AnimState = UnitAnimState.Idle;
                return;
            }
            u.PossessProgress = MathF.Min(1.0f, u.PossessProgress + dt / 0.72f);
            u.Vx = 0f; u.Vz = 0f; u.Waypoints.Clear(); CancelPendingAttack(u);
            u.AnimState = UnitAnimState.Attack;
            if (Hypot(target.X - u.X, target.Z - u.Z) > 0.05f)
                u.Rotation = MathF.Atan2(target.X - u.X, target.Z - u.Z);
            target.StunTimer = MathF.Max(target.StunTimer, 0.12f);
            target.BeingPossessedById = u.Id;

            if (u.PossessProgress >= 0.28f)
            {
                float diveT = Math.Clamp((u.PossessProgress - 0.28f) / 0.72f, 0f, 1f);
                float ease = diveT * diveT * diveT;
                u.X = u.PossessStartPos.X + (target.X - u.PossessStartPos.X) * ease;
                u.Z = u.PossessStartPos.Z + (target.Z - u.PossessStartPos.Z) * ease;
                u.Y = Map.SampleHeight(u.X, u.Z);
            }

            if (u.PossessProgress >= 1.0f)
            {
                target.BeingPossessedById = -1;
                target.StunTimer = 0f;
                u.PossessingTargetId = -1;
                u.PossessProgress = 0f;

                int origTeam = target.Team;
                int spiritTeam = u.Team;
                target.PossessedOriginalTeam = origTeam;
                target.PossessedByTeam = spiritTeam;
                target.PossessedSpiritHp = MathF.Max(85f, u.Hp);
                target.PossessedTimer = 15.0f;
                target.Team = spiritTeam;
                target.Selected = false;
                target.Stance = Stance.Aggressive;
                target.IsAutoAcquireOrder = false;
                CancelPendingAttack(target);

                // Immediately turn the possessed unit against its nearest former ally!
                UnitEntity? formerAlly = null;
                float bestAllyDist = float.PositiveInfinity;
                for (int ai = 0; ai < Units.Count; ai++)
                {
                    var ally = Units[ai];
                    if (ally.Id == target.Id || ally.Team != origTeam || ally.Hp <= 0f || ally.GarrisonedInId >= 0)
                        continue;
                    float ad = Hypot(ally.X - target.X, ally.Z - target.Z);
                    if (ad < bestAllyDist) { bestAllyDist = ad; formerAlly = ally; }
                }
                formerAlly ??= FindNearestHostileUnit(target.X, target.Z, spiritTeam, 24f, 0f, true, allowNeutralShumon: false);

                if (formerAlly != null)
                {
                    target.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = formerAlly.Id, HasTargetPos = true, TargetPos = new Vec2(formerAlly.X, formerAlly.Z) };
                    AssignUnitPath(target, formerAlly.X, formerAlly.Z, false);
                }
                else
                {
                    target.Order = new UnitOrder { Kind = OrderKind.Idle };
                    target.Waypoints.Clear();
                }

                // Despawn the diving spirit body while inside host (will emerge with PossessionUsed = true when 15s ends or host dies!)
                u.Hp = 0f;
                u.Selected = false;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                u.DeathTimer = DeathDespawnSeconds + 1f;
                RecomputePopulation(origTeam);
                RecomputePopulation(spiritTeam);
                EmitEvent(SimEventType.DemonPossess, spiritTeam, target.X, target.Y + 1f, target.Z, target.Id);
            }
        }

        private void UpdateJorogumoState(UnitEntity u, float dt)
        {
            if (u.JorogumoMorphTimer > 0f) u.JorogumoMorphTimer = MathF.Max(0f, u.JorogumoMorphTimer - dt);
            if (u.JorogumoEatTimer > 0f)
            {
                u.JorogumoEatTimer = MathF.Max(0f, u.JorogumoEatTimer - dt);
                u.JorogumoMutated = true;
                u.Hp = MathF.Min(u.MaxHp, u.Hp + 28f * dt);
                u.JorogumoEatVfxTick -= dt;
                if (u.JorogumoEatVfxTick <= 0f)
                {
                    u.JorogumoEatVfxTick = 0.55f;
                    EmitEvent(SimEventType.DemonJorogumoEat, u.Team, u.X, u.Y + 0.6f, u.Z, u.Id, "tick");
                }
                return;
            }
            if (u.JorogumoCombatCooldown > 0f) u.JorogumoCombatCooldown = MathF.Max(0f, u.JorogumoCombatCooldown - dt);

            bool enemyNear = FindNearestHostileUnit(u.X, u.Z, u.Team, 9.8f, 0f, false, allowNeutralShumon: false) != null ||
                             FindNearestHostileBuilding(u.X, u.Z, u.Team, 9.8f, allowNeutralShumon: false) != null;

            // Also transform reliably when explicitly ordered to attack a unit/building/guardian within 10.5m
            if (!enemyNear && u.Order.Kind == OrderKind.AttackUnit && u.Order.TargetId >= 0)
            {
                if (_unitById.TryGetValue(u.Order.TargetId, out var t) && t.Hp > 0f && t.GarrisonedInId < 0 &&
                    !IsAirborneUnit(t) && Hypot(t.X - u.X, t.Z - u.Z) <= 10.5f)
                    enemyNear = true;
            }
            else if (!enemyNear && u.Order.Kind == OrderKind.AttackBuilding && u.Order.TargetId >= 0)
            {
                if (_buildingById.TryGetValue(u.Order.TargetId, out var b) && b.Hp > 0f &&
                    Hypot(b.X - u.X, b.Z - u.Z) <= 10.5f)
                    enemyNear = true;
            }
            else if (!enemyNear && u.Order.Kind == OrderKind.AttackAnimal && u.Order.TargetId >= 0)
            {
                if (_animalById.TryGetValue(u.Order.TargetId, out var a) && !a.Dead &&
                    Hypot(a.X - u.X, a.Z - u.Z) <= 10.5f)
                    enemyNear = true;
            }

            if (enemyNear)
            {
                u.JorogumoCombatCooldown = 6.0f;
                if (!u.JorogumoMutated)
                {
                    u.JorogumoMutated = true;
                    u.JorogumoMorphTimer = 0.72f;
                    u.AnimTime = 0f;
                    u.AnimState = UnitAnimState.Transform;
                    EmitEvent(SimEventType.DemonJorogumoMorph, u.Team, u.X, u.Y + 0.8f, u.Z, u.Id);
                }
            }
            else if (u.JorogumoCombatCooldown <= 0f)
            {
                u.JorogumoMutated = false;
            }
        }

        private void UpdateOndekoState(UnitEntity u, float dt)
        {
            if (!IsValidTeam(u.Team)) return;
            float oniScore = MathF.Max(0f, -Players[u.Team].Alignment);
            float oniMult = oniScore >= 400f ? 1.35f : oniScore >= 200f ? 1.15f : 1.0f;

            _ondekoTargets.Clear();
            int activeCount = 0;
            _spatial.QueryRadius(u.X, u.Z, 8.6f, Units, _ondekoScratch);
            int unitCount = Units.Count;
            for (int k = 0; k < _ondekoScratch.Count; k++)
            {
                int idx = _ondekoScratch[k];
                if ((uint)idx >= (uint)unitCount) continue;
                var v = Units[idx];
                if (v.DanceDrainedById == u.Id && v.Hp > 0f)
                {
                    if (Hypot(v.X - u.X, v.Z - u.Z) > 8.5f) { v.DanceDrainedById = -1; v.DanceTranceTimer = 0f; }
                    else { _ondekoTargets.Add(v); activeCount++; }
                }
            }

            if (activeCount < 3 && u.Order.Kind != OrderKind.Move && SunmoPeaceTimer <= 0f)
            {
                bool attackingShumon = u.Order.Kind == OrderKind.AttackUnit &&
                    _unitById.TryGetValue(u.Order.TargetId, out var ordT) && ordT.Team == TeamConstants.NeutralShumon;
                for (int k = 0; k < _ondekoScratch.Count && activeCount < 3; k++)
                {
                    int idx = _ondekoScratch[k];
                    if ((uint)idx >= (uint)unitCount) continue;
                    var v = Units[idx];
                    if (v.Hp <= 0f || !AreTeamsHostile(u.Team, v.Team) ||
                        v.Team == TeamConstants.NeutralPeasants || v.Team == TeamConstants.NeutralEdoia || v.Team == TeamConstants.NeutralQuest ||
                        (!attackingShumon && v.Team == TeamConstants.NeutralShumon) ||
                        v.Kind == UnitKind.KansaiDragon || IsAirborneUnit(v) || v.InvulnerableTimer > 0f ||
                        v.StealthTimer > 0f || v.DanceDrainedById >= 0)
                        continue;
                    if (Hypot(v.X - u.X, v.Z - u.Z) <= 7.4f)
                    {
                        v.DanceDrainedById = u.Id;
                        v.DanceTranceTimer = 0.6f;
                        _ondekoTargets.Add(v);
                        activeCount++;
                    }
                }
            }

            if (activeCount > 0)
            {
                for (int k = 0; k < _ondekoTargets.Count; k++)
                {
                    _ondekoTargets[k].DanceTranceTimer = 0.6f;
                    _ondekoTargets[k].DanceDrainedById = u.Id;
                }
                u.OndekoDrainTick -= dt;
                if (u.OndekoDrainTick <= 0f)
                {
                    u.OndekoDrainTick = 0.25f;
                    float drainDmg = MathF.Max(1f, MathF.Round(12f * 0.25f * oniMult));
                    float totalDrained = 0f;
                    for (int k = 0; k < _ondekoTargets.Count; k++)
                    {
                        var v = _ondekoTargets[k];
                        if (v.Hp <= 0f) continue;
                        float pHp = v.Hp;
                        ApplyDamageToUnit(v, drainDmg, DamageType.Spirit, u.Team, 0.14f, false, u.Id);
                        totalDrained += MathF.Max(0f, pHp - v.Hp);
                    }
                    if (totalDrained > 0f && u.Hp > 0f)
                        u.Hp = MathF.Min(u.MaxHp, u.Hp + totalDrained * 0.4f);
                }
                u.OndekoDanceVfxTick -= dt;
                if (u.OndekoDanceVfxTick <= 0f)
                {
                    u.OndekoDanceVfxTick = 0.45f;
                    EmitEvent(SimEventType.DemonOndekoDance, u.Team, u.X, u.Y + 1.2f, u.Z, u.Id);
                }
            }

            bool closeEnemy = SunmoPeaceTimer <= 0f && FindNearestHostileUnit(u.X, u.Z, u.Team, 3.2f, 0f, false, allowNeutralShumon: false) != null;
            if (activeCount > 0 || closeEnemy)
            {
                u.OndekoSpinning = true;
                u.OndekoSpinTick -= dt;
                if (u.OndekoSpinTick <= 0f)
                {
                    u.OndekoSpinTick = 0.85f;
                    float spinDmg = MathF.Max(1f, MathF.Round(8f * oniMult));
                    bool attackingShumon = u.Order.Kind == OrderKind.AttackUnit &&
                        _unitById.TryGetValue(u.Order.TargetId, out var ordT) && ordT.Team == TeamConstants.NeutralShumon;
                    _spatial.QueryRadius(u.X, u.Z, 3.2f, Units, _ondekoScratch);
                    CopySpatialUnits(_ondekoScratch, _ondekoTargets);
                    for (int k = 0; k < _ondekoTargets.Count; k++)
                    {
                        var e = _ondekoTargets[k];
                        if (e.Hp <= 0f) continue;
                        if (AreTeamsHostile(u.Team, e.Team) && e.Team != TeamConstants.NeutralPeasants &&
                            (attackingShumon || e.Team != TeamConstants.NeutralShumon) && !IsAirborneUnit(e))
                            ApplyDamageToUnit(e, spinDmg, DamageType.Spirit, u.Team, 0.16f, false, u.Id);
                    }
                    EmitEvent(SimEventType.DemonOndekoSpin, u.Team, u.X, u.Y + 0.8f, u.Z, u.Id);
                }
            }
            else
            {
                u.OndekoSpinning = false;
            }
        }

        private bool UpdateSuuibaLeap(UnitEntity u, float dt)
        {
            if (u.SuuibaLeapCooldown > 0f) u.SuuibaLeapCooldown = MathF.Max(0f, u.SuuibaLeapCooldown - dt);
            if (u.SuuibaLeapTimer > 0f)
            {
                float dur = MathF.Max(0.2f, u.SuuibaLeapDuration);
                u.SuuibaLeapTimer = MathF.Max(0f, u.SuuibaLeapTimer - dt);
                float p = Math.Clamp(1f - u.SuuibaLeapTimer / dur, 0f, 1f);
                u.X = u.SuuibaLeapStartX + (u.SuuibaLeapEndX - u.SuuibaLeapStartX) * p;
                u.Z = u.SuuibaLeapStartZ + (u.SuuibaLeapEndZ - u.SuuibaLeapStartZ) * p;
                u.Y = Map.SampleHeight(u.X, u.Z) + MathF.Sin(p * MathF.PI) * 4.4f;
                u.Vx = 0f; u.Vz = 0f; u.AnimState = UnitAnimState.Leap;
                CancelPendingAttack(u);

                if (u.SuuibaLeapTimer <= 0f)
                {
                    u.X = u.SuuibaLeapEndX; u.Z = u.SuuibaLeapEndZ;
                    u.Y = Map.SampleHeight(u.X, u.Z);
                    u.AnimState = UnitAnimState.Attack;
                    u.AttackCooldown = 0.35f;
                    if (SunmoPeaceTimer <= 0f)
                    {
                        float totalDealt = 0f;
                        _spatial.QueryRadius(u.X, u.Z, 3.8f, Units, _suuibaScratch);
                        CopySpatialUnits(_suuibaScratch, _suuibaTargets);
                        for (int k = 0; k < _suuibaTargets.Count; k++)
                        {
                            var e = _suuibaTargets[k];
                            if (e.Hp <= 0f || !AreTeamsHostile(u.Team, e.Team) || e.Team == TeamConstants.NeutralPeasants || IsAirborneUnit(e)) continue;
                            float pHp = e.Hp;
                            float slamDmg = MathF.Max(1f, MathF.Round(ComputeUnitAttackOutput(u, e).damage * 1.25f));
                            ApplyDamageToUnit(e, slamDmg, DamageType.Melee, u.Team, 0.28f, false, u.Id);
                            ApplyKnockback(e, u.X, u.Z, 3.6f);
                            totalDealt += MathF.Max(0f, pHp - e.Hp);
                        }
                        if (totalDealt > 0f) u.Hp = MathF.Min(u.MaxHp, u.Hp + MathF.Round(totalDealt * 0.55f));
                    }
                    EmitEvent(SimEventType.DemonSuuibaBloodNova, u.Team, u.X, u.Y + 0.9f, u.Z, u.Id);
                }
                return true;
            }

            if (u.SuuibaLeapCooldown <= 0f && SunmoPeaceTimer <= 0f && u.Order.Kind != OrderKind.Move && u.Stance != Stance.StandGround)
            {
                _spatial.QueryRadius(u.X, u.Z, 13.5f, Units, _suuibaScratch);
                UnitEntity? prey = null;
                float bestDist = float.PositiveInfinity;
                int unitCount = Units.Count;
                for (int k = 0; k < _suuibaScratch.Count; k++)
                {
                    int idx = _suuibaScratch[k];
                    if ((uint)idx >= (uint)unitCount) continue;
                    var e = Units[idx];
                    if (e.Hp <= 0f || !AreTeamsHostile(u.Team, e.Team) || e.Team == TeamConstants.NeutralPeasants ||
                        e.Team == TeamConstants.NeutralEdoia || e.Team == TeamConstants.NeutralQuest ||
                        e.Team == TeamConstants.NeutralShumon || IsAirborneUnit(e) || e.StealthTimer > 0f) continue;
                    float d = Hypot(e.X - u.X, e.Z - u.Z);
                    if (d < 4.5f || d > 13.5f) continue;
                    var ac = GameData.GetUnit(e.Kind).ArmorClasses;
                    bool isBackline = (ac & (ArmorClass.Archer | ArmorClass.Siege | ArmorClass.Gunpowder)) != 0;
                    if (isBackline && d < bestDist) { bestDist = d; prey = e; }
                }
                if (prey != null)
                {
                    u.SuuibaLeapCooldown = 6.5f;
                    u.SuuibaLeapDuration = 0.58f;
                    u.SuuibaLeapTimer = 0.58f;
                    u.SuuibaLeapStartX = u.X; u.SuuibaLeapStartZ = u.Z;
                    u.SuuibaLeapEndX = Math.Clamp(prey.X, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    u.SuuibaLeapEndZ = Math.Clamp(prey.Z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    u.Rotation = MathF.Atan2(u.SuuibaLeapEndX - u.X, u.SuuibaLeapEndZ - u.Z);
                    u.AnimState = UnitAnimState.Leap;
                    CancelPendingAttack(u);
                    EmitEvent(SimEventType.DemonSuuibaLeap, u.Team, u.X, u.Y + 0.5f, u.Z, u.Id);
                    return true;
                }
            }
            return false;
        }

        // =========================================================================
        // PROJECTILES
        // =========================================================================

        private void SpawnProjectile(
            ProjectileKind kind, int team, float damage, DamageType dmgType, float bonusVsBldg, float splashRadius,
            Vec3 startPos, Vec3 targetPos, int targetId, PendingTargetType targetType, float speed, float arcHeight,
            bool isFlaming = false, float curveOffset = 0f, int sourceAnimalId = -1,
            float effectSlow = 0f, float effectBurn = 0f, float effectStun = 0f, float knockback = 0f,
            int sourceUnitId = -1)
        {
            bool flaming = isFlaming || kind == ProjectileKind.DragonFireball || kind == ProjectileKind.OniMagmaRock;
            Projectiles.Add(new ProjectileEntity
            {
                Id = _nextId++, Kind = kind, Team = team, Damage = damage, DamageType = dmgType,
                BonusVsBuilding = bonusVsBldg, SplashRadius = splashRadius, StartPos = startPos, Pos = startPos,
                TargetPos = targetPos, TargetId = targetId, TargetType = targetType, Speed = speed,
                ArcHeight = arcHeight, Progress = 0f, IsFlaming = flaming, CurveOffset = curveOffset,
                SourceUnitId = sourceUnitId, SourceAnimalId = sourceAnimalId, EffectSlow = effectSlow, EffectBurn = effectBurn,
                EffectStun = effectStun, KnockbackForce = knockback
            });
        }

        private void UpdateProjectiles(float dt)
        {
            for (int i = Projectiles.Count - 1; i >= 0; i--)
            {
                var p = Projectiles[i];
                if (p.TargetType == PendingTargetType.Unit && _unitById.TryGetValue(p.TargetId, out var tu) && tu.Hp > 0f)
                    p.TargetPos = new Vec3(tu.X, tu.Y + 0.9f, tu.Z);

                float dx = p.TargetPos.X - p.StartPos.X;
                float dy = p.TargetPos.Y - p.StartPos.Y;
                float dz = p.TargetPos.Z - p.StartPos.Z;
                float totalDist = MathF.Max(0.5f, MathF.Sqrt(dx * dx + dy * dy + dz * dz));
                p.Progress += (p.Speed / totalDist) * dt;

                if (p.Progress >= 1.0f)
                {
                    p.Pos = p.TargetPos;
                    ResolveProjectileImpact(p);
                    Projectiles.RemoveAt(i);
                }
                else
                {
                    float t = p.Progress;
                    float arc = MathF.Sin(t * MathF.PI) * p.ArcHeight;
                    float latX = 0f, latZ = 0f;
                    if (MathF.Abs(p.CurveOffset) > 0.01f)
                    {
                        float hLen = MathF.Max(0.1f, Hypot(dx, dz));
                        float curve = MathF.Sin(t * MathF.PI) * p.CurveOffset;
                        latX = (-dz / hLen) * curve;
                        latZ = (dx / hLen) * curve;
                    }
                    p.Pos = new Vec3(p.StartPos.X + dx * t + latX, p.StartPos.Y + dy * t + arc, p.StartPos.Z + dz * t + latZ);
                }
            }
        }

        private void ResolveProjectileImpact(ProjectileEntity p)
        {
            bool isFireProj = p.IsFlaming || p.Kind == ProjectileKind.DragonFireball || p.Kind == ProjectileKind.OniMagmaRock;
            if (p.SplashRadius > 0.1f)
            {
                _spatial.QueryRadius(p.TargetPos.X, p.TargetPos.Z, p.SplashRadius + 1.0f, Units, _projSplashScratch);
                CopySpatialUnits(_projSplashScratch, _projSplashTargets);
                for (int k = 0; k < _projSplashTargets.Count; k++)
                {
                    var u = _projSplashTargets[k];
                    if (u.Hp <= 0f || (p.Team >= 0 && !AreTeamsHostile(p.Team, u.Team))) continue;
                    float d = Hypot(u.X - p.TargetPos.X, u.Z - p.TargetPos.Z);
                    if (d <= p.SplashRadius + u.Radius)
                    {
                        float falloff = 1f - (d / (p.SplashRadius + u.Radius)) * 0.45f;
                        ApplyDamageToUnit(u, MathF.Max(1f, MathF.Round(p.Damage * falloff)), p.DamageType, p.Team, 0.22f, isFireProj, p.SourceUnitId);
                        if (p.EffectSlow > 0f) u.SlowTimer = MathF.Max(u.SlowTimer, p.EffectSlow);
                        if (isFireProj) IgniteUnit(u, MathF.Max(4.0f, p.EffectBurn));
                        else if (p.EffectBurn > 0f) IgniteUnit(u, p.EffectBurn);
                        if (p.EffectStun > 0f) u.StunTimer = MathF.Max(u.StunTimer, p.EffectStun);
                        if (p.KnockbackForce > 0f) ApplyKnockback(u, p.TargetPos.X, p.TargetPos.Z, p.KnockbackForce);
                    }
                }
                for (int j = 0; j < Buildings.Count; j++)
                {
                    var b = Buildings[j];
                    if (b.Hp <= 0f || (p.Team >= 0 && !AreTeamsHostile(p.Team, b.Team))) continue;
                    if (Hypot(b.X - p.TargetPos.X, b.Z - p.TargetPos.Z) <= p.SplashRadius + b.Radius)
                        ApplyDamageToBuilding(b, p.Damage + p.BonusVsBuilding, p.DamageType, p.Team);
                }
            }
            else if (p.TargetType == PendingTargetType.Unit && _unitById.TryGetValue(p.TargetId, out var u) && u.Hp > 0f)
            {
                ApplyDamageToUnit(u, p.Damage, p.DamageType, p.Team, 0.22f, isFireProj, p.SourceUnitId);
                if (p.EffectSlow > 0f) u.SlowTimer = MathF.Max(u.SlowTimer, p.EffectSlow);
                if (isFireProj) IgniteUnit(u, MathF.Max(4.0f, p.EffectBurn));
                else if (p.EffectBurn > 0f) IgniteUnit(u, p.EffectBurn);
                if (p.EffectStun > 0f) u.StunTimer = MathF.Max(u.StunTimer, p.EffectStun);
                if (p.KnockbackForce > 0f) ApplyKnockback(u, p.StartPos.X, p.StartPos.Z, p.KnockbackForce);
            }
            else if (p.TargetType == PendingTargetType.Building && _buildingById.TryGetValue(p.TargetId, out var b) && b.Hp > 0f)
            {
                ApplyDamageToBuilding(b, p.Damage + p.BonusVsBuilding, p.DamageType, p.Team);
            }
            string projDetail = isFireProj ? "fire:" + EnumCodec.ToKey(p.Kind) : EnumCodec.ToKey(p.Kind);
            EmitEvent(SimEventType.ProjectileHit, Math.Max(0, p.Team), p.TargetPos.X, p.TargetPos.Y, p.TargetPos.Z, p.Id, projDetail);
        }

        private static float GetProjectileArcHeight(ProjectileKind k) => k switch
        {
            ProjectileKind.Boulder => 4.5f,
            ProjectileKind.MusketBall => 0.15f,
            ProjectileKind.Shuriken => 0.3f,
            ProjectileKind.DragonFireball => 1.4f,
            _ => 1.8f,
        };

        private static SimEventType GetFireEventType(ProjectileKind k) => k switch
        {
            ProjectileKind.MusketBall => SimEventType.MusketFired,
            ProjectileKind.Shuriken => SimEventType.ShurikenFired,
            ProjectileKind.Boulder => SimEventType.OzutsuFired,
            _ => SimEventType.ArrowFired,
        };

        // =========================================================================
        // ANIMALS, AMATERASU WOLF & YOKAI TREASURE GUARDIANS
        // =========================================================================

        private void ApplyDamageToAnimal(AnimalEntity animal, float damage, UnitEntity? attacker)
        {
            if (animal.Dead || animal.IsSacred) return;
            animal.Hp = MathF.Max(0f, animal.Hp - damage);
            animal.HitFlashTimer = 0.22f;
            if (animal.Hp > 0f && animal.IsMythic && animal.IsHostile && attacker != null && attacker.Hp > 0f &&
                TeamConstants.IsPlayableTeam(attacker.Team) && Hypot(attacker.X - animal.HomePos.X, attacker.Z - animal.HomePos.Z) <= 12.0f)
            {
                animal.TargetUnitId = attacker.Id;
            }
            if (animal.Hp <= 0f)
            {
                animal.Dead = true;
                animal.TargetUnitId = -1;
                animal.AnimState = UnitAnimState.Death;
                if (animal.GrappleTargetId >= 0 && _unitById.TryGetValue(animal.GrappleTargetId, out var g))
                    g.GrappledByAnimalId = -1;
                if (attacker != null && TeamConstants.IsPlayableTeam(attacker.Team))
                {
                    if (animal.Kind == NatureKind.Deer)
                    {
                        Players[attacker.Team].Resources.Food += animal.FoodRemaining;
                        EmitEvent(SimEventType.ButcherGather, attacker.Team, animal.X, animal.Y + 0.6f, animal.Z, attacker.Id, "deer_harvest");
                    }
                    if (animal.IsMythic)
                        GrantHeroXpNear(attacker.Team, animal.X, animal.Z, 85f);
                }
            }
        }

        private void UpdateAnimalsAndTreasures(float dt)
        {
            _amaterasuBlessingTimer = MathF.Max(0f, _amaterasuBlessingTimer - dt);

            for (int i = 0; i < Animals.Count; i++)
            {
                var a = Animals[i];
                if (a.Dead) continue;
                if (a.HitFlashTimer > 0f) a.HitFlashTimer = MathF.Max(0f, a.HitFlashTimer - dt);
                if (a.AttackCooldown > 0f) a.AttackCooldown = MathF.Max(0f, a.AttackCooldown - dt);
                if (a.SpecialCooldown > 0f) a.SpecialCooldown = MathF.Max(0f, a.SpecialCooldown - dt);

                if (a.Kind == NatureKind.AmaterasuWolf && _amaterasuBlessingTimer <= 0f)
                {
                    _spatial.QueryRadius(a.X, a.Z, AmaterasuBlessingRadius, Units, _spatialScratch);
                    int uCount = Units.Count;
                    for (int k = 0; k < _spatialScratch.Count; k++)
                    {
                        int idx = _spatialScratch[k];
                        if ((uint)idx >= (uint)uCount) continue;
                        var u = Units[idx];
                        if (!TeamConstants.IsPlayableTeam(u.Team) || u.Hp <= 0f) continue;
                        u.Hp = MathF.Min(u.MaxHp, u.Hp + AmaterasuHealAmount);
                        Players[u.Team].Spirit = MathF.Min(Players[u.Team].MaxSpirit, Players[u.Team].Spirit + AmaterasuSpiritBonus);
                        _amaterasuBlessingTimer = AmaterasuBlessingCooldown;
                        EmitEvent(SimEventType.AmaterasuBlessing, u.Team, a.X, a.Y + 1.2f, a.Z, a.Id);
                        break;
                    }
                    continue;
                }

                if (a.IsMythic && a.IsHostile)
                {
                    // Guard shrine with tight 7.5m trespass trigger & 12.0m leash around HomePos
                    UnitEntity? prey = null;
                    float bestD = float.PositiveInfinity;

                    if (a.TargetUnitId >= 0)
                    {
                        if (_unitById.TryGetValue(a.TargetUnitId, out var curTarget) &&
                            curTarget.Hp > 0f && curTarget.GarrisonedInId < 0 &&
                            TeamConstants.IsPlayableTeam(curTarget.Team) && curTarget.StealthTimer <= 0f &&
                            Hypot(curTarget.X - a.HomePos.X, curTarget.Z - a.HomePos.Z) <= 12.0f &&
                            Hypot(a.X - a.HomePos.X, a.Z - a.HomePos.Z) <= 12.0f)
                        {
                            prey = curTarget;
                            bestD = Hypot(curTarget.X - a.X, curTarget.Z - a.Z);
                        }
                        else
                        {
                            a.TargetUnitId = -1;
                        }
                    }

                    if (prey == null)
                    {
                        _spatial.QueryRadius(a.HomePos.X, a.HomePos.Z, 7.5f, Units, _spatialScratch);
                        int uCount = Units.Count;
                        for (int k = 0; k < _spatialScratch.Count; k++)
                        {
                            int idx = _spatialScratch[k];
                            if ((uint)idx >= (uint)uCount) continue;
                            var u = Units[idx];
                            if (!TeamConstants.IsPlayableTeam(u.Team) || u.Hp <= 0f || u.GarrisonedInId >= 0 || u.StealthTimer > 0f) continue;
                            if (Hypot(u.X - a.HomePos.X, u.Z - a.HomePos.Z) > 7.5f) continue;
                            float d = Hypot(u.X - a.X, u.Z - a.Z);
                            if (d < bestD) { bestD = d; prey = u; }
                        }
                        if (prey != null) a.TargetUnitId = prey.Id;
                    }

                    if (prey != null)
                    {
                        a.Rotation = MathF.Atan2(prey.X - a.X, prey.Z - a.Z);
                        if (bestD <= a.AttackRange + prey.Radius)
                        {
                            a.AnimState = UnitAnimState.Attack;
                            if (a.AttackCooldown <= 0f)
                            {
                                a.AttackCooldown = 1.65f;
                                a.AttackCounter++;
                                if (a.Kind == NatureKind.Oni)
                                {
                                    ApplyDamageToUnit(prey, a.AttackDamage, DamageType.Melee, TeamConstants.NeutralShumon);
                                    if (a.AttackCounter % 3 == 0)
                                    {
                                        ApplyKnockback(prey, a.X, a.Z, 6.5f);
                                        EmitEvent(SimEventType.YokaiOniSlam, 0, a.X, a.Y + 0.8f, a.Z, a.Id);
                                    }
                                }
                                else if (a.Kind == NatureKind.Tengu)
                                {
                                    SpawnProjectile(ProjectileKind.TenguWindBlade, TeamConstants.NeutralShumon, a.AttackDamage, DamageType.Spirit,
                                        0f, 1.5f, new Vec3(a.X, a.Y + 1.6f, a.Z), new Vec3(prey.X, prey.Y + 0.9f, prey.Z),
                                        prey.Id, PendingTargetType.Unit, 24f, 1.0f, knockback: 3.0f);
                                    EmitEvent(SimEventType.YokaiTenguGale, 0, a.X, a.Y + 1.6f, a.Z, a.Id);
                                }
                                else if (a.Kind == NatureKind.Kitsune)
                                {
                                    SpawnProjectile(ProjectileKind.KitsuneFoxfire, TeamConstants.NeutralShumon, a.AttackDamage, DamageType.Spirit,
                                        0f, 1.2f, new Vec3(a.X, a.Y + 1.4f, a.Z), new Vec3(prey.X, prey.Y + 0.9f, prey.Z),
                                        prey.Id, PendingTargetType.Unit, 20f, 1.2f, isFlaming: true, curveOffset: (a.AttackCounter % 2 == 0 ? 2.2f : -2.2f), effectBurn: 3.0f);
                                    EmitEvent(SimEventType.YokaiKitsuneFire, 0, a.X, a.Y + 1.4f, a.Z, a.Id);
                                }
                                else // Kappa
                                {
                                    ApplyDamageToUnit(prey, a.AttackDamage, DamageType.Melee, TeamConstants.NeutralShumon);
                                    prey.SlowTimer = MathF.Max(prey.SlowTimer, 2.0f);
                                    EmitEvent(SimEventType.YokaiKappaBite, 0, prey.X, prey.Y + 0.8f, prey.Z, a.Id);
                                }
                            }
                        }
                        else
                        {
                            float spd = 3.6f;
                            float nx = a.X + ((prey.X - a.X) / MathF.Max(0.01f, bestD)) * spd * dt;
                            float nz = a.Z + ((prey.Z - a.Z) / MathF.Max(0.01f, bestD)) * spd * dt;
                            if (Hypot(nx - a.HomePos.X, nz - a.HomePos.Z) > 12.0f)
                            {
                                a.TargetUnitId = -1;
                                a.AnimState = UnitAnimState.Walk;
                            }
                            else if (Nav.IsWorldWalkable(nx, nz))
                            {
                                a.X = nx; a.Z = nz; a.Y = Map.SampleHeight(nx, nz);
                                a.AnimState = UnitAnimState.Run;
                            }
                            else if (Nav.IsWorldWalkable(nx, a.Z))
                            {
                                a.X = nx; a.Y = Map.SampleHeight(a.X, a.Z);
                                a.AnimState = UnitAnimState.Run;
                            }
                            else if (Nav.IsWorldWalkable(a.X, nz))
                            {
                                a.Z = nz; a.Y = Map.SampleHeight(a.X, a.Z);
                                a.AnimState = UnitAnimState.Run;
                            }
                            else
                            {
                                a.AnimState = UnitAnimState.Idle;
                            }
                        }
                    }
                    else
                    {
                        float dHome = Hypot(a.HomePos.X - a.X, a.HomePos.Z - a.Z);
                        if (dHome > 2.5f)
                        {
                            a.Rotation = MathF.Atan2(a.HomePos.X - a.X, a.HomePos.Z - a.Z);
                            a.X += ((a.HomePos.X - a.X) / dHome) * 3.0f * dt;
                            a.Z += ((a.HomePos.Z - a.Z) / dHome) * 3.0f * dt;
                            a.Y = Map.SampleHeight(a.X, a.Z);
                            a.AnimState = UnitAnimState.Walk;
                        }
                        else a.AnimState = UnitAnimState.Idle;
                    }
                }
            }

            // Check treasure shrine claims when all guardians are slain
            for (int i = 0; i < Treasures.Count; i++)
            {
                var tr = Treasures[i];
                if (tr.Claimed) continue;
                bool anyAlive = false;
                for (int g = 0; g < tr.GuardianIds.Count; g++)
                    if (_animalById.TryGetValue(tr.GuardianIds[g], out var ga) && !ga.Dead) { anyAlive = true; break; }
                if (anyAlive) continue;

                _spatial.QueryRadius(tr.X, tr.Z, 4.5f, Units, _spatialScratch);
                int uCount = Units.Count;
                for (int k = 0; k < _spatialScratch.Count; k++)
                {
                    int idx = _spatialScratch[k];
                    if ((uint)idx >= (uint)uCount) continue;
                    var u = Units[idx];
                    if (!TeamConstants.IsPlayableTeam(u.Team) || u.Hp <= 0f) continue;
                    tr.Claimed = true;
                    tr.ClaimedBy = u.Team;
                    var pl = Players[u.Team];
                    pl.Resources.AddAll(tr.RewardResources);
                    if (tr.RewardSpirit > 0f) pl.Spirit = MathF.Min(pl.MaxSpirit, pl.Spirit + tr.RewardSpirit);
                    if (tr.HasRewardUnit && tr.RewardUnitCount > 0)
                    {
                        for (int r = 0; r < tr.RewardUnitCount; r++)
                            SpawnUnitEntity(u.Team, tr.RewardUnit, tr.X + (r - 0.5f) * 1.5f, tr.Z + 1.5f, 0f);
                        RecomputePopulation(u.Team);
                    }
                    EmitEvent(SimEventType.TreasureClaimed, u.Team, tr.X, tr.Y + 1.2f, tr.Z, tr.Id, tr.Name);
                    break;
                }
            }
        }

        // =========================================================================
        // SPATIAL TARGET FINDERS
        // =========================================================================

        private UnitEntity? FindNearestHostileUnit(
            float x, float z, int myTeam, float maxRange, float minRange, bool canHitAir,
            bool allowNeutralShumon = true, bool prioritizeCombat = false)
        {
            _spatial.QueryRadius(x, z, maxRange, Units, _spatialScratch);
            UnitEntity? bestCombat = null;
            float bestCombatD = maxRange;
            UnitEntity? bestOther = null;
            float bestOtherD = maxRange;
            int uCount = Units.Count;

            for (int k = 0; k < _spatialScratch.Count; k++)
            {
                int idx = _spatialScratch[k];
                if ((uint)idx >= (uint)uCount) continue;
                var u = Units[idx];
                if (u.Hp <= 0f || u.GarrisonedInId >= 0 || !AreTeamsHostile(myTeam, u.Team)) continue;
                if (u.Team == TeamConstants.NeutralPeasants || u.Team == TeamConstants.NeutralEdoia || u.Team == TeamConstants.NeutralQuest) continue;
                if (!allowNeutralShumon && u.Team == TeamConstants.NeutralShumon) continue;
                if (u.StealthTimer > 0f) continue;
                if (!canHitAir && IsAirborneUnit(u)) continue;
                float d = Hypot(u.X - x, u.Z - z);
                if (d < minRange || d > maxRange) continue;

                if (prioritizeCombat)
                {
                    bool isCombat = u.Kind != UnitKind.Villager && GameData.GetUnit(u.Kind).Attack > 0f;
                    if (isCombat)
                    {
                        if (d <= bestCombatD) { bestCombatD = d; bestCombat = u; }
                    }
                    else
                    {
                        if (d <= bestOtherD) { bestOtherD = d; bestOther = u; }
                    }
                }
                else
                {
                    if (d <= bestOtherD) { bestOtherD = d; bestOther = u; }
                }
            }
            return prioritizeCombat ? (bestCombat ?? bestOther) : bestOther;
        }

        private BuildingEntity? FindNearestHostileBuilding(
            float x, float z, int myTeam, float maxRange, bool allowNeutralShumon = true)
        {
            BuildingEntity? best = null;
            float bestD = maxRange;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Hp <= 0f || !AreTeamsHostile(myTeam, b.Team)) continue;
                if (b.Team == TeamConstants.NeutralPeasants || b.Team == TeamConstants.NeutralEdoia || b.Team == TeamConstants.NeutralQuest) continue;
                if (!allowNeutralShumon && b.Team == TeamConstants.NeutralShumon) continue;
                float d = Hypot(b.X - x, b.Z - z);
                if (d <= bestD + b.Radius) { bestD = d; best = b; }
            }
            return best;
        }

        private AnimalEntity? FindNearestHostileAnimal(float x, float z, float maxRange)
        {
            AnimalEntity? best = null;
            float bestD = maxRange;
            for (int i = 0; i < Animals.Count; i++)
            {
                var a = Animals[i];
                if (a.Dead || !a.IsHostile || a.IsSacred) continue;
                float d = Hypot(a.X - x, a.Z - z);
                if (d <= bestD) { bestD = d; best = a; }
            }
            return best;
        }
    }
}
