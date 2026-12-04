using System;
using System.Collections.Generic;
using System.Globalization;

namespace KamisOfSengoku.Sim
{
    public sealed partial class RtsSimulation
    {
        private static readonly float[] DeerFleeSteerAngles = { 0f, 0.6f, -0.6f, 1.25f, -1.25f, 2.0f, -2.0f };
        private readonly List<(UnitEntity unit, float dist)> _sortScratch = new(16);
        private readonly Dictionary<int, float> _unitStuckTimers = new(128);
        private readonly Dictionary<int, int> _unitStuckCount = new(128);
        private readonly Dictionary<int, (float x, float z, float time)> _unitProgressCheck = new(128);
        private readonly Dictionary<(int unitId, int nodeId), float> _unitBlockedNodes = new(64);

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
                if (u.FreezeTimer > 0f) u.FreezeTimer = MathF.Max(0f, u.FreezeTimer - dt);
                if (u.FrostBrittleTimer > 0f) u.FrostBrittleTimer = MathF.Max(0f, u.FrostBrittleTimer - dt);
                if (u.FrostShieldTimer > 0f) u.FrostShieldTimer = MathF.Max(0f, u.FrostShieldTimer - dt);
                if (u.InvulnerableTimer > 0f) u.InvulnerableTimer = MathF.Max(0f, u.InvulnerableTimer - dt);
                if (u.TranscendenceTimer > 0f) u.TranscendenceTimer = MathF.Max(0f, u.TranscendenceTimer - dt);
                if (u.CurseTimer > 0f) u.CurseTimer = MathF.Max(0f, u.CurseTimer - dt);
                if (u.SolarBuffTimer > 0f) u.SolarBuffTimer = MathF.Max(0f, u.SolarBuffTimer - dt);
                if (u.CommanderAuraTimer > 0f) u.CommanderAuraTimer = MathF.Max(0f, u.CommanderAuraTimer - dt);
                if (u.IsSquadCommander && u.Hp > 0f && u.GarrisonedInId < 0)
                {
                    u.CommanderAuraTimer = MathF.Max(u.CommanderAuraTimer, 0.45f);
                    // General Daimyo projects 12.0m Bushido Aura (+20% atk, +10% spd, +1 armor); other Squad Commanders 10.5m
                    float auraR = u.Kind == UnitKind.Daimyo ? 12.0f : 10.5f;
                    _spatial.QueryRadius(u.X, u.Z, auraR, Units, _hatamotoAuraScratch);
                    int uc = Units.Count;
                    for (int k = 0; k < _hatamotoAuraScratch.Count; k++)
                    {
                        int idx = _hatamotoAuraScratch[k];
                        if ((uint)idx >= (uint)uc) continue;
                        var ally = Units[idx];
                        if (AreTeamsAllied(u.Team, ally.Team) && ally.Hp > 0f && ally.GarrisonedInId < 0 &&
                            ally.Kind != UnitKind.Villager && ally.Kind != UnitKind.PeacefulPeasant)
                            ally.CommanderAuraTimer = MathF.Max(ally.CommanderAuraTimer, 0.55f);
                    }
                }
                if (u.SmokeDashCooldown > 0f) u.SmokeDashCooldown = MathF.Max(0f, u.SmokeDashCooldown - dt);
                if (u.WarCryCooldown > 0f) u.WarCryCooldown = MathF.Max(0f, u.WarCryCooldown - dt);
                if (u.StealthTimer > 0f) u.StealthTimer = MathF.Max(0f, u.StealthTimer - dt);
                if (u.StealthCooldown > 0f) u.StealthCooldown = MathF.Max(0f, u.StealthCooldown - dt);
                if (u.FireBombCooldown > 0f) u.FireBombCooldown = MathF.Max(0f, u.FireBombCooldown - dt);
                if (u.HurtTimer > 0f) u.HurtTimer = MathF.Max(0f, u.HurtTimer - dt);
                if (u.FleeTimer > 0f) u.FleeTimer = MathF.Max(0f, u.FleeTimer - dt);
                if (u.ProvokedTimer > 0f) u.ProvokedTimer = MathF.Max(0f, u.ProvokedTimer - dt);
                if (u.AttackReleaseTimer > 0f) u.AttackReleaseTimer = MathF.Max(0f, u.AttackReleaseTimer - dt);
                if (u.ManualOrderGraceTimer > 0f) u.ManualOrderGraceTimer = MathF.Max(0f, u.ManualOrderGraceTimer - dt);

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
                if (u.TanzenDemonBloodTimer > 0f) regen += 26f;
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

                // Burn DoT with proper caster/DPS attribution (never blame Team 0 when unknown burn ticks on NeutralPeasants!)
                if (u.BurnTimer > 0f)
                {
                    u.BurnTimer = MathF.Max(0f, u.BurnTimer - dt);
                    u.BurnTickTimer -= dt;
                    if (u.BurnTickTimer <= 0f)
                    {
                        u.BurnTickTimer = 0.5f;
                        int burnSrc = u.BurnSourceTeam >= 0
                            ? u.BurnSourceTeam
                            : (u.Team == TeamConstants.NeutralPeasants
                                ? TeamConstants.NeutralShumon
                                : (u.Team == 0 ? 1 : 0));
                        float tickDmg = MathF.Max(1f, MathF.Round(MathF.Max(4f, u.BurnDps) * 0.5f));
                        ApplyDamageToUnit(u, tickDmg, DamageType.Spirit, burnSrc, 0.14f, true, u.BurnSourceUnitId);
                        if (u.Hp <= 0f) continue;
                    }
                    if (u.BurnTimer <= 0f)
                    {
                        u.BurnDps = 8f;
                        u.BurnSourceTeam = -1;
                        u.BurnSourceUnitId = -1;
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
                                IgniteUnit(enemy, 4.0f, 8f, u.Team, u.Id);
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
                        vic.CorpseConsumed = true; // Prevent nearby regular demons from double-eating Onijutsu's victim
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

                // 1.25s cinematic Demon Feast after mortal kill (strictly ONE regular demon per corpse; Hero Onijutsu uses Skill 3)
                if (u.DemonFeastTimer > 0f)
                {
                    u.DemonFeastTimer = MathF.Max(0f, u.DemonFeastTimer - dt);
                    u.FeastProgress = MathF.Min(1.0f, u.FeastProgress + dt / 1.25f);
                    if (u.FeastProgress >= 0.70f && !u.FeastHealed)
                    {
                        u.FeastHealed = true;
                        float heal = MathF.Round(32f + MathF.Min(42f, u.MaxHp * 0.14f));
                        u.Hp = MathF.Min(u.MaxHp, u.Hp + heal);
                        EmitEvent(SimEventType.DemonFeastKill, u.Team,
                            u.X + MathF.Sin(u.Rotation) * 0.55f, u.Y + 1.15f, u.Z + MathF.Cos(u.Rotation) * 0.55f,
                            u.Id, $"+{heal}");
                    }
                    if (u.DemonFeastTimer <= 0f)
                    {
                        u.FeastVictimId = -1;
                        u.FeastProgress = 0f;
                        u.FeastHealed = false;
                    }
                    CancelPendingAttack(u);
                    u.Vx = 0f;
                    u.Vz = 0f;
                    u.AnimState = UnitAnimState.Eat;
                    u.Y = Map.SampleHeight(u.X, u.Z);
                    continue;
                }

                // Scavenge unclaimed fresh mortal enemy corpse within 5.5m if regular demon is idle / post-kill
                if (IsRegularDemonUnit(u) && u.FeastVictimId < 0 && u.JorogumoEatTimer <= 0f && u.SuuibaLeapTimer <= 0f &&
                    u.PendingAttackTimer <= 0f && u.Order.Kind == OrderKind.Idle && (Tick + u.Id) % 4 == 0 &&
                    TryScavengeNearbyCorpse(u))
                {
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

                // Dancing trance victim (held by Ondeko — preserve midair suspension if caught mid-flight!)
                if (u.DanceTranceTimer > 0f)
                {
                    u.DanceTranceTimer = MathF.Max(0f, u.DanceTranceTimer - dt);
                    u.AnimState = UnitAnimState.DanceSpin;
                    u.Vx = 0f; u.Vz = 0f;
                    float gyTrance = Map.SampleHeight(u.X, u.Z);
                    if (u.Y > gyTrance + 0.30f || u.SuuibaLeapTimer > 0f)
                    {
                        u.SuuibaLeapTimer = 0f;
                        u.Y = MathF.Max(u.Y, gyTrance + 1.35f);
                    }
                    if (u.DanceTranceTimer <= 0f)
                    {
                        u.DanceDrainedById = -1;
                        u.Y = gyTrance;
                    }
                    continue;
                }

                // Demon Suuiba backline blood-leap
                if (u.Kind == UnitKind.DemonSuuiba && UpdateSuuibaLeap(u, dt))
                    continue;

                // Hero Tanzen Water-Breathing Leap / Spin / Blood of Mujin
                if (u.Kind == UnitKind.HeroTanzen && UpdateTanzenAbilities(u, dt))
                    continue;

                // Apply knockback decay
                if (MathF.Abs(u.KnockVx) > 0.05f || MathF.Abs(u.KnockVz) > 0.05f)
                {
                    if (!float.IsFinite(u.KnockVx) || !float.IsFinite(u.KnockVz))
                    {
                        u.KnockVx = 0f; u.KnockVz = 0f;
                    }
                    else
                    {
                        float nx = Math.Clamp(u.X + u.KnockVx * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        float nz = Math.Clamp(u.Z + u.KnockVz * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        if (IsUnitFlying(u) || (Nav.IsWorldWalkable(nx, nz) && IsSpotClearOfSolidBuildings(nx, nz, u.Radius + 0.24f)))
                        {
                            u.X = nx; u.Z = nz;
                        }
                        else
                        {
                            u.KnockVx *= 0.2f;
                            u.KnockVz *= 0.2f;
                        }
                        ResolveSolidBuildingCollision(u);
                        ResolveSolidResourceCollision(u);
                        float decay = MathF.Exp(-8.5f * dt);
                        u.KnockVx *= decay;
                        u.KnockVz *= decay;
                    }
                }

                // Hero cast animation lock
                if (u.HeroCastAnimTimer > 0f)
                {
                    u.HeroCastAnimTimer = MathF.Max(0f, u.HeroCastAnimTimer - dt);
                    u.AnimState = u.HeroCastAnimState;
                    continue;
                }

                if (u.StunTimer > 0f || u.FreezeTimer > 0f || u.GrappledByAnimalId >= 0)
                {
                    u.Vx = 0f; u.Vz = 0f;
                    CancelPendingAttack(u);
                    continue;
                }

                // Trojan Ram Bomb Cart automatic contact detonation when directed into enemies or enemy structures
                if (u.Kind == UnitKind.RamBombCart && SunmoPeaceTimer <= 0f &&
                    (u.Order.Kind == OrderKind.Move || u.Order.Kind == OrderKind.AttackMove))
                {
                    if (CheckRamBombCartContactDetonation(u))
                        continue;
                }

                // Tied captive villagers bound to wooden stakes MUST NEVER walk, flee, or perform orders until freed!
                if (u.IsCaptiveTied)
                {
                    u.Vx = 0f;
                    u.Vz = 0f;
                    u.Waypoints.Clear();
                    u.QueuedOrders.Clear();
                    u.FleeToBuildingId = -1;
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                    u.AnimState = UnitAnimState.Idle;
                    u.GatherTool = VillagerTool.None;
                    u.Y = Map.SampleHeight(u.X, u.Z);
                    continue;
                }

                // Peaceful peasants fleeing into their home building when village is attacked
                if (u.Kind == UnitKind.PeacefulPeasant && u.FleeToBuildingId >= 0)
                {
                    if (_buildingById.TryGetValue(u.FleeToBuildingId, out var shelter) && shelter.Hp > 0f && shelter.IsConstructed)
                    {
                        float dSh = Hypot(shelter.X - u.X, shelter.Z - u.Z);
                        if (dSh <= shelter.Radius + u.Radius + 1.05f)
                        {
                            u.GarrisonedInId = shelter.Id;
                            if (!shelter.GarrisonedUnitIds.Contains(u.Id))
                                shelter.GarrisonedUnitIds.Add(u.Id);
                            u.FleeToBuildingId = -1;
                            u.Selected = false;
                            u.Vx = 0f; u.Vz = 0f;
                            u.Waypoints.Clear();
                            u.Order = new UnitOrder { Kind = OrderKind.Idle };
                            continue;
                        }
                        if (u.Waypoints.Count == 0 || (Tick + u.Id) % 12 == 0)
                            AssignUnitPath(u, shelter.X, shelter.Z, false);
                        if (!MoveAlongWaypoints(u, stats, dt))
                        {
                            float dirX = (shelter.X - u.X) / MathF.Max(0.05f, dSh);
                            float dirZ = (shelter.Z - u.Z) / MathF.Max(0.05f, dSh);
                            float spd = GetEffectiveUnitSpeed(u, stats);
                            u.X = Math.Clamp(u.X + dirX * spd * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                            u.Z = Math.Clamp(u.Z + dirZ * spd * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                            u.Y = Map.SampleHeight(u.X, u.Z);
                            u.Rotation = MathF.Atan2(dirX, dirZ);
                            u.AnimState = UnitAnimState.Run;
                        }
                        continue;
                    }
                    u.FleeToBuildingId = -1;
                }

                // Smart Villager Self-Preservation: periodic threat awareness & smooth return-to-work after fleeing
                if (u.Kind == UnitKind.Villager && TeamConstants.IsPlayableTeam(u.Team) && SunmoPeaceTimer <= 0f)
                {
                    if (u.FleeTimer <= 0f && (u.PreFleeGatherNodeId >= 0 || u.PreFleeEnterpriseId > 0) && u.Order.Kind == OrderKind.Idle)
                    {
                        if (!HasVillagerThreatNearby(u, 11.5f, out _, out _))
                            ResumeVillagerPreFleeWork(u);
                    }
                    else if (u.ManualOrderGraceTimer <= 0f && u.FleeTimer <= 0.8f && (Tick + u.Id) % 9 == 0 &&
                             (u.Order.Kind == OrderKind.Idle || u.Order.Kind == OrderKind.Gather ||
                              u.Order.Kind == OrderKind.ReturnResource || u.Order.Kind == OrderKind.Build ||
                              u.Order.Kind == OrderKind.Repair))
                    {
                        if (HasVillagerThreatNearby(u, 6.8f, out float thX, out float thZ))
                            TriggerVillagerSelfPreservation(u, thX, thZ);
                    }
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
                        if (AreTeamsAllied(u.Team, ally.Team) && ally.Hp > 0f && ally.Hp < ally.MaxHp)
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
                    bool pendingValid = false;
                    if (u.PendingAttackTargetType == PendingTargetType.Unit &&
                        _unitById.TryGetValue(u.PendingAttackTargetId, out var ptu) &&
                        ptu.Hp > 0f && ptu.GarrisonedInId < 0 && ptu.StealthTimer <= 0f && !IsTrojanDisguisedFor(ptu, u.Kind))
                    {
                        pendingValid = true;
                        u.Rotation = MathF.Atan2(ptu.X - u.X, ptu.Z - u.Z);
                    }
                    else if (u.PendingAttackTargetType == PendingTargetType.Building &&
                             _buildingById.TryGetValue(u.PendingAttackTargetId, out var ptb) &&
                             ptb.Hp > 0f)
                    {
                        pendingValid = true;
                        u.Rotation = MathF.Atan2(ptb.X - u.X, ptb.Z - u.Z);
                    }
                    else if (u.PendingAttackTargetType == PendingTargetType.Animal &&
                             _animalById.TryGetValue(u.PendingAttackTargetId, out var pta) &&
                             !pta.Dead)
                    {
                        pendingValid = true;
                        u.Rotation = MathF.Atan2(pta.X - u.X, pta.Z - u.Z);
                    }

                    if (!pendingValid)
                    {
                        CancelPendingAttack(u);
                        // Fall through so attacker immediately re-acquires or advances on the same tick!
                    }
                    else
                    {
                        if (u.PendingBombThrow)
                            u.AnimState = UnitAnimState.ThrowBomb;
                        u.PendingAttackTimer -= dt;
                        if (u.PendingAttackTimer <= 0f)
                            ResolvePendingAttack(u);
                        continue;
                    }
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

                // Every-tick anti-trap guard: guarantee NO grounded unit is ever trapped inside a solid building or tree/mine!
                if (!IsUnitFlying(u) && u.GarrisonedInId < 0)
                {
                    ResolveSolidBuildingCollision(u);
                    ResolveSolidResourceCollision(u);
                    if (u.Team == TeamConstants.NeutralShumon)
                    {
                        UpdateShumonStuckWatchdog(u, dt);
                        if (u.Kind == UnitKind.ShumonRider)
                            UpdateShumonRaiderBrain(u, dt);
                    }
                }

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
                            u.GatherTool = VillagerTool.None;
                            u.GuardPos = next.TargetPos;
                            u.HasGuardPos = true;
                            u.HasFinalFacing = next.HasFinalFacing;
                            u.FinalFacing = next.FinalFacing;
                            u.Order = next;
                            AssignUnitPath(u, next.TargetPos.X, next.TargetPos.Z, false);
                            return true;
                        }
                        break;

                    case OrderKind.Gather:
                        if (_buildingById.TryGetValue(next.TargetId, out var tgtBldg) && tgtBldg.Hp > 0f)
                        {
                            if (tgtBldg.EnterpriseId > 0 && IsAlliedEnterpriseForTeam(tgtBldg.EnterpriseId, u.Team) &&
                                _enterpriseById.TryGetValue(tgtBldg.EnterpriseId, out var qEnt) &&
                                qEnt.Status == 2 && qEnt.ResourceRemaining > 0.05f &&
                                CountEnterpriseWorkers(qEnt.Id, u.Id) < NeutralEnterpriseEntity.MaxWorkersPerEnterprise)
                            {
                                var entMain = _buildingById.TryGetValue(qEnt.MainBuildingId, out var mb) ? mb : tgtBldg;
                                u.HasTargetGatherKind = true;
                                u.TargetGatherKind = qEnt.YieldKind;
                                u.LastGatherNodeId = entMain.Id;
                                u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = entMain.Id, HasTargetPos = true, TargetPos = new Vec2(entMain.X, entMain.Z) };
                                int slot = GetEnterpriseWorkerSlot(qEnt, u.Id);
                                if (qEnt.HasWorkSpots)
                                {
                                    Vec2 wp = GetEnterpriseWorkPos(qEnt, entMain, slot);
                                    AssignUnitPath(u, wp.X, wp.Z, false);
                                }
                                else
                                {
                                    AssignApproachPath(u, entMain.X, entMain.Z, entMain.Radius + u.Radius + 0.65f, false);
                                }
                                return true;
                            }
                            if (tgtBldg.Kind == BuildingKind.Farm && tgtBldg.FoodRemaining > 0.05f)
                            {
                                if (!IsFarmOccupiedByAnother(tgtBldg.Id, u.Id))
                                {
                                    u.HasTargetGatherKind = true;
                                    u.TargetGatherKind = ResourceKind.Food;
                                    u.LastGatherNodeId = tgtBldg.Id;
                                    u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = tgtBldg.Id, HasTargetPos = true, TargetPos = new Vec2(tgtBldg.X, tgtBldg.Z) };
                                    AssignApproachPath(u, tgtBldg.X, tgtBldg.Z, 1.15f, false);
                                    return true;
                                }
                            }
                        }
                        else if (_resourceById.TryGetValue(next.TargetId, out var node) && !node.Depleted && node.Amount > 0f)
                        {
                            AssignGatherNode(u, node);
                            return true;
                        }
                        break;

                    case OrderKind.AttackUnit:
                        if (_unitById.TryGetValue(next.TargetId, out var tu) && tu.Hp > 0f && tu.GarrisonedInId < 0 &&
                            !IsTrojanDisguisedFor(tu, u.Kind) &&
                            (AreTeamsHostile(u.Team, tu.Team) || (Config.DiplomacyMode && next.AllowPartnerAttack && AreTeamsAllied(u.Team, tu.Team))))
                        {
                            u.IsAutoAcquireOrder = false;
                            u.HasGuardPos = false;
                            u.Order = new UnitOrder
                            {
                                Kind = OrderKind.AttackUnit, TargetId = tu.Id, HasTargetPos = true, TargetPos = new Vec2(tu.X, tu.Z),
                                AllowPartnerAttack = next.AllowPartnerAttack,
                            };
                            AssignUnitPath(u, tu.X, tu.Z, false);
                            return true;
                        }
                        break;

                    case OrderKind.AttackBuilding:
                        if (_buildingById.TryGetValue(next.TargetId, out var tb) && tb.Hp > 0f &&
                            (AreTeamsHostile(u.Team, tb.Team) || (Config.DiplomacyMode && next.AllowPartnerAttack && AreTeamsAllied(u.Team, tb.Team))))
                        {
                            u.IsAutoAcquireOrder = false;
                            u.HasGuardPos = false;
                            u.Order = new UnitOrder
                            {
                                Kind = OrderKind.AttackBuilding, TargetId = tb.Id, HasTargetPos = true, TargetPos = new Vec2(tb.X, tb.Z),
                                AllowPartnerAttack = next.AllowPartnerAttack,
                            };
                            AssignUnitPath(u, tb.X, tb.Z, false);
                            return true;
                        }
                        break;

                    case OrderKind.AttackAnimal:
                        if (_animalById.TryGetValue(next.TargetId, out var ta) && !ta.IsSacred)
                        {
                            if (!ta.Dead)
                            {
                                u.IsAutoAcquireOrder = false;
                                u.HasGuardPos = false;
                                u.HasFinalFacing = false;
                                u.FormationMoveSpeedCap = 0f;
                                if (u.Kind == UnitKind.Villager && ta.Kind == NatureKind.Deer)
                                    u.GatherTool = VillagerTool.Spear;
                                u.Order = new UnitOrder { Kind = OrderKind.AttackAnimal, TargetId = ta.Id, HasTargetPos = true, TargetPos = new Vec2(ta.X, ta.Z) };
                                AssignUnitPath(u, ta.X, ta.Z, false);
                                return true;
                            }
                            if (ta.Kind == NatureKind.Deer && ta.CarcassNodeId >= 0 && GameData.GetUnit(u.Kind).CanGather &&
                                _resourceById.TryGetValue(ta.CarcassNodeId, out var cNode) && !cNode.Depleted && cNode.Amount > 0.05f)
                            {
                                AssignGatherNode(u, cNode);
                                return true;
                            }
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
                    u.FormationMoveSpeedCap = 0f;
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
                    u.GatherTool = VillagerTool.None;
                    if (u.Order.Kind == OrderKind.AttackMove && stats.Attack > 0f && SunmoPeaceTimer <= 0f && (Tick + u.Id) % 4 == 0)
                    {
                        if (TryAutoAcquireTarget(u, stats)) return;
                    }
                    if (!MoveAlongWaypoints(u, stats, dt))
                    {
                        if (TryAdvanceQueuedOrder(u)) break;
                        if (u.HasFinalFacing)
                        {
                            u.Rotation = u.FinalFacing;
                            u.HasFinalFacing = false;
                        }
                        u.FormationMoveSpeedCap = 0f;
                        u.Order = new UnitOrder { Kind = OrderKind.Idle };
                        if (u.Kind == UnitKind.PeacefulPeasant || u.Kind == UnitKind.EdoiaVillager)
                        {
                            _peasantAmbientTimers[u.Id] = 4.0f + _rng.NextFloat() * 5.0f;
                            var (act, tool) = PickAuthenticPeasantIdleActivity(u);
                            _peasantIdleTask[u.Id] = act;
                            u.AnimState = act;
                            u.GatherTool = tool;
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

        private static void GetBuildingObbHalfExtents(BuildingEntity b, out float halfW, out float halfD)
        {
            if (b.Kind == BuildingKind.Wall)
            {
                halfW = 4.20f;
                halfD = 0.96f;
            }
            else if (b.Kind == BuildingKind.Gate && b.GateLocked)
            {
                halfW = 2.75f;
                halfD = 1.38f;
            }
            else
            {
                float h = b.Radius * 0.94f;
                halfW = h;
                halfD = h;
            }
        }

        private static float ComputeDistanceToBuildingSurface(BuildingEntity b, float x, float z)
        {
            GetBuildingObbHalfExtents(b, out float hw, out float hd);
            float dx = x - b.X;
            float dz = z - b.Z;
            float cosR = MathF.Cos(b.Rotation);
            float sinR = MathF.Sin(b.Rotation);
            float lx = dx * cosR - dz * sinR;
            float lz = dx * sinR + dz * cosR;
            float cx = Math.Clamp(lx, -hw, hw);
            float cz = Math.Clamp(lz, -hd, hd);
            return Hypot(lx - cx, lz - cz);
        }

        private bool IsNearWaterBridge(float x, float z)
        {
            if (Map.IsWater(x, z) || !Nav.IsWorldWalkable(x, z)) return false;
            bool wPosX = Map.IsWater(x + 3.6f, z) || Map.IsWater(x + 4.4f, z);
            bool wNegX = Map.IsWater(x - 3.6f, z) || Map.IsWater(x - 4.4f, z);
            bool wPosZ = Map.IsWater(x, z + 3.6f) || Map.IsWater(x, z + 4.4f);
            bool wNegZ = Map.IsWater(x, z - 3.6f) || Map.IsWater(x, z - 4.4f);
            if ((wPosX && wNegX) || (wPosZ && wNegZ)) return true;

            bool wPP = Map.IsWater(x + 2.8f, z + 2.8f) || Map.IsWater(x + 3.8f, z + 3.8f);
            bool wNN = Map.IsWater(x - 2.8f, z - 2.8f) || Map.IsWater(x - 3.8f, z - 3.8f);
            bool wPN = Map.IsWater(x + 2.8f, z - 2.8f) || Map.IsWater(x + 3.8f, z - 3.8f);
            bool wNP = Map.IsWater(x - 2.8f, z + 2.8f) || Map.IsWater(x - 3.8f, z + 3.8f);
            if ((wPP && wNN) || (wPN && wNP)) return true;

            int cardWater = (wPosX ? 1 : 0) + (wNegX ? 1 : 0) + (wPosZ ? 1 : 0) + (wNegZ ? 1 : 0);
            return cardWater >= 2;
        }

        private bool IsNearAnyWater(float x, float z) =>
            IsNearWaterBridge(x, z) ||
            Map.IsWater(x + 4.2f, z) || Map.IsWater(x - 4.2f, z) ||
            Map.IsWater(x, z + 4.2f) || Map.IsWater(x, z - 4.2f);

        private void UpdateShumonStuckWatchdog(UnitEntity u, float dt)
        {
            if (u.Hp <= 0f || u.GarrisonedInId >= 0) return;

            // Immediate ejection if a Shumon nomad ever overlaps a solid building footprint
            if (!IsSpotClearOfSolidBuildings(u.X, u.Z, u.Radius + 0.28f))
            {
                if (TryFindClearNonBuildingSpot(u.X, u.Z, u.Radius, 1.8f, out float fx, out float fz))
                {
                    u.X = fx;
                    u.Z = fz;
                    u.Y = Map.SampleHeight(fx, fz);
                    u.ShumonLastX = fx;
                    u.ShumonLastZ = fz;
                    u.ShumonStuckTimer = 0f;
                    u.Waypoints.Clear();
                    if (u.Order.Kind != OrderKind.Idle)
                        AssignTargetApproachPath(u, true, ((u.Id + Tick) % 2 == 0) ? 4 : -4);
                }
                return;
            }

            bool isTryingToMove =
                u.Order.Kind == OrderKind.Move ||
                u.Order.Kind == OrderKind.AttackMove ||
                u.Order.Kind == OrderKind.Patrol ||
                u.Order.Kind == OrderKind.AttackUnit ||
                u.Order.Kind == OrderKind.AttackBuilding;

            if (!isTryingToMove || u.PendingAttackTimer > 0f || u.AnimState == UnitAnimState.Attack || u.AnimState == UnitAnimState.Attack2)
            {
                u.ShumonStuckTimer = 0f;
                u.ShumonLastX = u.X;
                u.ShumonLastZ = u.Z;
                return;
            }

            // Don't treat a Shumon nomad standing in melee range waiting for AttackCooldown as stuck!
            if (u.Order.Kind == OrderKind.AttackUnit &&
                _unitById.TryGetValue(u.Order.TargetId, out var tgtU) && tgtU.Hp > 0f)
            {
                float meleePad = IsMeleeOnlyAttacker(u.Kind) ? (u.Radius + 0.45f) : 0f;
                if (Hypot(tgtU.X - u.X, tgtU.Z - u.Z) <= GetEffectiveUnitRange(u) + tgtU.Radius + meleePad + 0.35f)
                {
                    u.ShumonStuckTimer = 0f;
                    u.ShumonLastX = u.X;
                    u.ShumonLastZ = u.Z;
                    return;
                }
            }
            else if (u.Order.Kind == OrderKind.AttackBuilding &&
                     _buildingById.TryGetValue(u.Order.TargetId, out var tgtB) && tgtB.Hp > 0f)
            {
                if (ComputeDistanceToBuildingSurface(tgtB, u.X, u.Z) <= GetEffectiveUnitRange(u) + u.Radius + 0.65f)
                {
                    u.ShumonStuckTimer = 0f;
                    u.ShumonLastX = u.X;
                    u.ShumonLastZ = u.Z;
                    return;
                }
            }

            float moved = Hypot(u.X - u.ShumonLastX, u.Z - u.ShumonLastZ);
            if (moved >= 0.45f)
            {
                u.ShumonStuckTimer = 0f;
                u.ShumonLastX = u.X;
                u.ShumonLastZ = u.Z;
                return;
            }

            u.ShumonStuckTimer += dt;
            if (u.ShumonStuckTimer >= 1.4f)
            {
                u.ShumonStuckTimer = 0f;
                float nudgedX = u.X, nudgedZ = u.Z;
                bool nudged = false;

                bool nearBridgeOrWater = IsNearAnyWater(u.X, u.Z);
                if (nearBridgeOrWater)
                {
                    u.BridgePassTimer = 2.2f;
                    // Nudge 1.2m strictly toward next walkable waypoint / target direction instead of random radial angles into the river!
                    float aimX = u.X, aimZ = u.Z;
                    bool hasAim = false;
                    if (u.Waypoints.Count > 0)
                    {
                        aimX = u.Waypoints[0].X;
                        aimZ = u.Waypoints[0].Z;
                        hasAim = true;
                    }
                    else if (u.Order.HasTargetPos)
                    {
                        aimX = u.Order.TargetPos.X;
                        aimZ = u.Order.TargetPos.Z;
                        hasAim = true;
                    }

                    if (hasAim)
                    {
                        float fdx = aimX - u.X;
                        float fdz = aimZ - u.Z;
                        float flen = Hypot(fdx, fdz);
                        if (flen > 0.1f)
                        {
                            float baseAng = MathF.Atan2(fdz, fdx);
                            float[] angOffsets = { 0f, 0.28f, -0.28f, 0.55f, -0.55f };
                            float[] stepDists = { 1.2f, 0.85f, 1.6f };
                            for (int di = 0; di < stepDists.Length && !nudged; di++)
                            {
                                float sd = stepDists[di];
                                for (int ai = 0; ai < angOffsets.Length && !nudged; ai++)
                                {
                                    float a = baseAng + angOffsets[ai];
                                    float cx = Math.Clamp(u.X + MathF.Cos(a) * sd, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                                    float cz = Math.Clamp(u.Z + MathF.Sin(a) * sd, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                                    if (!Map.IsWater(cx, cz) && Nav.IsWorldWalkable(cx, cz) && IsSpotClearOfSolidBuildings(cx, cz, u.Radius + 0.15f))
                                    {
                                        nudgedX = cx; nudgedZ = cz; nudged = true;
                                    }
                                }
                            }
                        }
                    }
                }

                if (!nudged && !nearBridgeOrWater)
                {
                    for (int attempt = 0; attempt < 8 && !nudged; attempt++)
                    {
                        float ang = ((u.Id + Tick + attempt) % 8) * (MathF.PI * 0.25f);
                        float candX = Math.Clamp(u.X + MathF.Cos(ang) * 3.0f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                        float candZ = Math.Clamp(u.Z + MathF.Sin(ang) * 3.0f, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                        if (TryFindClearNonBuildingSpot(candX, candZ, u.Radius, 1.8f, out float cx, out float cz) &&
                            Hypot(cx - u.X, cz - u.Z) >= 0.55f)
                        {
                            nudgedX = cx; nudgedZ = cz; nudged = true;
                        }
                    }
                }
                if (!nudged && !nearBridgeOrWater && TryFindClearNonBuildingSpot(u.X, u.Z, u.Radius, 1.8f, out float fx, out float fz))
                {
                    nudgedX = fx; nudgedZ = fz;
                }

                u.X = nudgedX;
                u.Z = nudgedZ;
                u.Y = Map.SampleHeight(u.X, u.Z);
                u.ShumonLastX = u.X;
                u.ShumonLastZ = u.Z;
                u.Waypoints.Clear();

                if ((u.Order.Kind == OrderKind.Move || u.Order.Kind == OrderKind.AttackMove || u.Order.Kind == OrderKind.Patrol) &&
                    u.Order.HasTargetPos && !IsSpotClearOfSolidBuildings(u.Order.TargetPos.X, u.Order.TargetPos.Z, u.Radius + 1.4f))
                {
                    if (TryFindClearNonBuildingSpot(u.Order.TargetPos.X, u.Order.TargetPos.Z, u.Radius, 1.8f, out float gx, out float gz))
                    {
                        var ord = u.Order;
                        ord.TargetPos = new Vec2(gx, gz);
                        u.Order = ord;
                    }
                }
                AssignTargetApproachPath(u, true, ((u.Id + Tick) % 2 == 0) ? 4 : -4);
            }
        }

        private void UpdateShumonRaiderBrain(UnitEntity u, float dt)
        {
            if (u.Hp <= 0f || u.GarrisonedInId >= 0) return;

            if (u.Order.Kind == OrderKind.Idle)
                u.ShumonIdleTimer += dt;
            else
                u.ShumonIdleTimer = 0f;

            bool onBridge = IsNearWaterBridge(u.X, u.Z);
            bool needOrder = (onBridge && u.Order.Kind == OrderKind.Idle) ||
                             (u.Order.Kind == OrderKind.Idle && u.ShumonIdleTimer >= 1.5f);
            if (!needOrder) return;

            u.ShumonIdleTimer = 0f;
            if (onBridge) u.BridgePassTimer = MathF.Max(u.BridgePassTimer, 2.2f);

            // 1. Engage nearest hostile unit within 26m if not in Sunmo Peace
            if (SunmoPeaceTimer <= 0f)
            {
                var enemy = FindNearestHostileUnit(u.X, u.Z, u.Team, 26f, 0f, false, allowNeutralShumon: false, prioritizeCombat: false);
                if (enemy != null)
                {
                    u.IsAutoAcquireOrder = false;
                    u.Order = new UnitOrder
                    {
                        Kind = OrderKind.AttackUnit,
                        TargetId = enemy.Id,
                        HasTargetPos = true,
                        TargetPos = new Vec2(enemy.X, enemy.Z),
                    };
                    AssignUnitPath(u, enemy.X, enemy.Z, true);
                    return;
                }

                // 2. Continue raiding assigned ShumonRaidTeam's living base / units with per-rider +/-4.0m stagger
                if (TeamConstants.IsPlayableTeam(u.ShumonRaidTeam) && !Players[u.ShumonRaidTeam].Defeated)
                {
                    float goalX = 0f, goalZ = 0f;
                    bool foundTarget = false;
                    float bestD = float.PositiveInfinity;

                    for (int bi = 0; bi < Buildings.Count; bi++)
                    {
                        var b = Buildings[bi];
                        if (b.Team != u.ShumonRaidTeam || b.Hp <= 0f) continue;
                        float d = Hypot(b.X - u.X, b.Z - u.Z);
                        if (d < bestD) { bestD = d; goalX = b.X; goalZ = b.Z; foundTarget = true; }
                    }
                    if (!foundTarget)
                    {
                        for (int ui = 0; ui < Units.Count; ui++)
                        {
                            var tu = Units[ui];
                            if (tu.Team != u.ShumonRaidTeam || tu.Hp <= 0f || tu.GarrisonedInId >= 0) continue;
                            float d = Hypot(tu.X - u.X, tu.Z - u.Z);
                            if (d < bestD) { bestD = d; goalX = tu.X; goalZ = tu.Z; foundTarget = true; }
                        }
                    }
                    if (!foundTarget && Map.HasPlayerBase[u.ShumonRaidTeam])
                    {
                        var bp = Map.PlayerBases[u.ShumonRaidTeam];
                        goalX = bp.X; goalZ = bp.Z;
                        foundTarget = true;
                    }

                    if (foundTarget)
                    {
                        float staggerAng = ((u.Id * 73) % 360) * (MathF.PI / 180f);
                        float tx = Math.Clamp(goalX + MathF.Cos(staggerAng) * 4.0f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                        float tz = Math.Clamp(goalZ + MathF.Sin(staggerAng) * 4.0f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                        if (TryFindClearNonBuildingSpot(tx, tz, u.Radius, 1.6f, out float cx, out float cz) && !IsNearWaterBridge(cx, cz))
                        {
                            tx = cx; tz = cz;
                        }
                        if (Hypot(tx - u.X, tz - u.Z) > 3.5f || onBridge)
                        {
                            u.Order = new UnitOrder { Kind = OrderKind.AttackMove, HasTargetPos = true, TargetPos = new Vec2(tx, tz), TargetId = -1 };
                            AssignUnitPath(u, tx, tz, true);
                            return;
                        }
                    }
                }

                // 3. Harass Edoia outskirts if standing far from Edoia (and not already right outside)
                float distEdoia = Hypot(_edoiaQuest.EdoiaCenter.X - u.X, _edoiaQuest.EdoiaCenter.Z - u.Z);
                float distHome = Hypot(_edoiaQuest.ShumonCenter.X - u.X, _edoiaQuest.ShumonCenter.Z - u.Z);
                if (_edoiaQuest.Phase != EdoiaQuestPhase.Completed && (onBridge || (distHome > 16f && distEdoia > 14f)))
                {
                    float staggerAng = ((u.Id * 97) % 360) * (MathF.PI / 180f);
                    float ex = Math.Clamp(_edoiaQuest.EdoiaCenter.X + (_edoiaQuest.ShumonCenter.X - _edoiaQuest.EdoiaCenter.X) * 0.18f + MathF.Cos(staggerAng) * 4.0f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                    float ez = Math.Clamp(_edoiaQuest.EdoiaCenter.Z + (_edoiaQuest.ShumonCenter.Z - _edoiaQuest.EdoiaCenter.Z) * 0.18f + MathF.Sin(staggerAng) * 4.0f, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                    if (TryFindClearNonBuildingSpot(ex, ez, u.Radius, 1.6f, out float cx, out float cz) && !IsNearWaterBridge(cx, cz))
                    {
                        u.Order = new UnitOrder { Kind = OrderKind.AttackMove, HasTargetPos = true, TargetPos = new Vec2(cx, cz), TargetId = -1 };
                        AssignUnitPath(u, cx, cz, true);
                        return;
                    }
                }
            }

            // 4. Fallback: return to a dry walkable non-bridge ring 7..11m from ShumonCenter (NEVER stay idle on a bridge!)
            float homeAngBase = ((u.Id * 137) % 360) * (MathF.PI / 180f);
            for (int attempt = 0; attempt < 12; attempt++)
            {
                float a = homeAngBase + attempt * (MathF.PI / 6f);
                float ringR = 7.0f + ((u.Id + attempt) % 5);
                float hx = Math.Clamp(_edoiaQuest.ShumonCenter.X + MathF.Cos(a) * ringR, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                float hz = Math.Clamp(_edoiaQuest.ShumonCenter.Z + MathF.Sin(a) * ringR, -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                if (!Map.IsWater(hx, hz) && Nav.IsWorldWalkable(hx, hz) && !IsNearWaterBridge(hx, hz) &&
                    IsSpotClearOfSolidBuildings(hx, hz, u.Radius + 0.6f))
                {
                    if (onBridge || Hypot(hx - u.X, hz - u.Z) > 3.0f)
                    {
                        u.Order = new UnitOrder
                        {
                            Kind = SunmoPeaceTimer > 0f ? OrderKind.Move : OrderKind.AttackMove,
                            HasTargetPos = true,
                            TargetPos = new Vec2(hx, hz),
                            TargetId = -1,
                        };
                        AssignUnitPath(u, hx, hz, true);
                    }
                    return;
                }
            }
        }

        private bool IsSpotClearOfSolidBuildings(float x, float z, float clearancePad)
        {
            for (int bi = 0; bi < Buildings.Count; bi++)
            {
                var b = Buildings[bi];
                if (b.Hp <= 0f || b.Kind == BuildingKind.Farm) continue;
                if (b.Kind == BuildingKind.Gate && b.IsConstructed && !b.GateLocked) continue;

                GetBuildingObbHalfExtents(b, out float hw, out float hd);
                float dx = x - b.X;
                float dz = z - b.Z;
                float maxBound = MathF.Max(hw, hd) * 1.42f + clearancePad;
                if (MathF.Abs(dx) > maxBound || MathF.Abs(dz) > maxBound) continue;

                float cosR = MathF.Cos(b.Rotation);
                float sinR = MathF.Sin(b.Rotation);
                float lx = dx * cosR - dz * sinR;
                float lz = dx * sinR + dz * cosR;
                float cx = Math.Clamp(lx, -hw, hw);
                float cz = Math.Clamp(lz, -hd, hd);
                float ox = lx - cx;
                float oz = lz - cz;
                if (ox * ox + oz * oz < clearancePad * clearancePad)
                    return false;
            }
            return true;
        }

        private bool IsSpotClearOfSolidResources(float x, float z, float clearancePad)
        {
            _resourceSpatial.QueryRadius(x, z, 3.2f, Resources, _resScratch);
            int rCount = Resources.Count;
            for (int k = 0; k < _resScratch.Count; k++)
            {
                int rIdx = _resScratch[k];
                if ((uint)rIdx >= (uint)rCount) continue;
                var r = Resources[rIdx];
                if (r.Depleted || r.Amount <= 0f || r.Kind == NatureKind.BerryBush || r.Kind == NatureKind.Deer) continue;
                float resRad = IsTreeKind(r.Kind) ? MathF.Max(0.55f, r.Radius * 0.58f) : (r.Radius * 0.78f);
                float minDist = resRad + clearancePad;
                float dx = x - r.X;
                float dz = z - r.Z;
                if (dx * dx + dz * dz < minDist * minDist)
                    return false;
            }
            return true;
        }

        private bool IsSpotClearOfUnits(float x, float z, float uRad)
        {
            for (int i = 0; i < Units.Count; i++)
            {
                var o = Units[i];
                if (o.Hp <= 0f || o.GarrisonedInId >= 0 || IsUnitFlying(o)) continue;
                float minD = (uRad + o.Radius) * 1.18f;
                float dx = o.X - x;
                float dz = o.Z - z;
                if (dx * dx + dz * dz < minD * minD)
                    return false;
            }
            return true;
        }

        private bool IsUnitActiveForHardCollision(UnitEntity u) =>
            u.Hp > 0f &&
            u.GarrisonedInId < 0 &&
            !IsUnitFlying(u) &&
            u.DevouredByHeroId < 0 &&
            u.BeingPossessedById < 0 &&
            u.EmergeTimer <= 0f &&
            u.AwakenDelay <= 0f &&
            u.PossessingTargetId < 0 &&
            u.SuuibaLeapTimer <= 0f;

        private bool IsValidHardPushSpot(float px, float pz, float uRadius) =>
            !Map.IsWater(px, pz) &&
            Nav.IsWorldWalkable(px, pz) &&
            IsSpotClearOfSolidBuildings(px, pz, uRadius + 0.12f);

        private void ResolveHardUnitCollisions()
        {
            int uCount = Units.Count;
            if (uCount < 2) return;

            if (_hardColTouchedStamp.Length < uCount)
            {
                int newCap = Math.Max(uCount * 2, 512);
                _hardColTouchedStamp = new int[newCap];
                _hardColDirtyStamp = new int[newCap];
            }

            _hardColStamp++;
            if (_hardColStamp <= 0)
            {
                Array.Clear(_hardColTouchedStamp, 0, _hardColTouchedStamp.Length);
                _hardColStamp = 1;
            }
            int stamp = _hardColStamp;

            _spatial.Rebuild(Units);
            var currDirty = _hardColDirtyA;
            var nextDirty = _hardColDirtyB;
            currDirty.Clear();

            for (int pass = 0; pass < 3; pass++)
            {
                nextDirty.Clear();
                _hardColPassStamp++;
                if (_hardColPassStamp <= 0)
                {
                    Array.Clear(_hardColDirtyStamp, 0, _hardColDirtyStamp.Length);
                    _hardColPassStamp = 1;
                }
                int passStamp = _hardColPassStamp;

                int iterCount = pass == 0 ? uCount : currDirty.Count;
                if (iterCount == 0) break;

                for (int idxIter = 0; idxIter < iterCount; idxIter++)
                {
                    int i = pass == 0 ? idxIter : currDirty[idxIter];
                    var u = Units[i];
                    if (!IsUnitActiveForHardCollision(u)) continue;

                    _spatial.QueryRadius(u.X, u.Z, u.Radius + 1.6f, Units, _hardColScratch);
                    int nCount = _hardColScratch.Count;
                    for (int k = 0; k < nCount; k++)
                    {
                        int j = _hardColScratch[k];
                        if ((uint)j >= (uint)uCount || j == i) continue;
                        var o = Units[j];
                        if (pass == 0 && o.Id <= u.Id) continue;
                        if (!IsUnitActiveForHardCollision(o)) continue;

                        bool enemyCombat = u.Team != o.Team &&
                            (u.Order.Kind == OrderKind.AttackUnit || o.Order.Kind == OrderKind.AttackUnit);
                        float minDist = (u.Radius + o.Radius) * (enemyCombat ? 1.06f : 1.18f);

                        float dx = o.X - u.X;
                        float dz = o.Z - u.Z;
                        float distSq = dx * dx + dz * dz;
                        if (distSq >= minDist * minDist) continue;

                        float nx, nz, dist;
                        if (distSq < 1e-6f)
                        {
                            float ang = ((unchecked((uint)(u.Id ^ o.Id) * 2654435761u)) % 360u) * (MathF.PI / 180f);
                            nx = MathF.Cos(ang);
                            nz = MathF.Sin(ang);
                            dist = 0f;
                        }
                        else
                        {
                            dist = MathF.Sqrt(distSq);
                            nx = dx / dist;
                            nz = dz / dist;
                        }

                        float overlap = minDist - dist;
                        float wU, wO;
                        if (u.IsCaptiveTied && o.IsCaptiveTied)
                        {
                            continue;
                        }
                        else if (u.IsCaptiveTied)
                        {
                            wU = 0f;
                            wO = 1f;
                        }
                        else if (o.IsCaptiveTied)
                        {
                            wU = 1f;
                            wO = 0f;
                        }
                        else
                        {
                            bool uStat = (u.Vx * u.Vx + u.Vz * u.Vz) < 0.04f || u.PendingAttackTimer > 0f ||
                                u.AnimState == UnitAnimState.Attack || u.AnimState == UnitAnimState.Attack2 ||
                                u.AnimState == UnitAnimState.ThrowBomb || u.AnimState == UnitAnimState.Chop ||
                                u.AnimState == UnitAnimState.Mine || u.AnimState == UnitAnimState.Farm ||
                                u.AnimState == UnitAnimState.Forage || u.AnimState == UnitAnimState.Butcher ||
                                u.AnimState == UnitAnimState.Build;
                            bool oStat = (o.Vx * o.Vx + o.Vz * o.Vz) < 0.04f || o.PendingAttackTimer > 0f ||
                                o.AnimState == UnitAnimState.Attack || o.AnimState == UnitAnimState.Attack2 ||
                                o.AnimState == UnitAnimState.ThrowBomb || o.AnimState == UnitAnimState.Chop ||
                                o.AnimState == UnitAnimState.Mine || o.AnimState == UnitAnimState.Farm ||
                                o.AnimState == UnitAnimState.Forage || o.AnimState == UnitAnimState.Butcher ||
                                o.AnimState == UnitAnimState.Build;

                            float baseWU = uStat == oStat ? 0.5f : (uStat ? 0.35f : 0.65f);
                            float baseWO = 1f - baseWU;
                            float radSum = MathF.Max(0.1f, u.Radius + o.Radius);
                            float radFactorU = o.Radius / radSum;
                            wU = baseWU * (0.75f + 0.5f * radFactorU);
                            wO = baseWO * (0.75f + 0.5f * (1f - radFactorU));
                            float wSum = wU + wO;
                            wU /= wSum;
                            wO /= wSum;

                            // Smooth right-hand-rule lateral pass ONLY when two moving units meet truly head-on (opposite velocities)
                            if (!uStat && !oStat && (u.Vx * o.Vx + u.Vz * o.Vz) < -1.0f &&
                                ((u.Vx - o.Vx) * nx + (u.Vz - o.Vz) * nz) > 0.5f)
                            {
                                float bx = nx - nz * 0.24f;
                                float bz = nz + nx * 0.24f;
                                float bInv = 1f / MathF.Sqrt(bx * bx + bz * bz);
                                nx = bx * bInv;
                                nz = bz * bInv;
                            }
                        }

                        // Narrow water-bridge anti-deadlock: allow moving units crossing a bridge in opposite
                        // directions or single-file to slip smoothly instead of wedging immobile against railings
                        bool pairOnBridge = u.BridgePassTimer > 0f || o.BridgePassTimer > 0f ||
                                            IsNearWaterBridge(u.X, u.Z) || IsNearWaterBridge(o.X, o.Z);
                        if (pairOnBridge)
                        {
                            bool uMoving = (u.Vx * u.Vx + u.Vz * u.Vz) >= 0.04f || u.Waypoints.Count > 0;
                            bool oMoving = (o.Vx * o.Vx + o.Vz * o.Vz) >= 0.04f || o.Waypoints.Count > 0;
                            if (uMoving && oMoving)
                            {
                                bool oppositeTraffic = (u.Vx * o.Vx + u.Vz * o.Vz) < -0.25f;
                                if (oppositeTraffic || (u.BridgePassTimer > 0f && o.BridgePassTimer > 0f))
                                    continue;
                                overlap *= 0.45f;
                            }
                        }

                        float ux = Math.Clamp(u.X - nx * (overlap * wU), -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        float uz = Math.Clamp(u.Z - nz * (overlap * wU), -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        float ox = Math.Clamp(o.X + nx * (overlap * wO), -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        float oz = Math.Clamp(o.Z + nz * (overlap * wO), -MapData.MapHalf + 2f, MapData.MapHalf - 2f);

                        bool canU = wU > 0f && IsValidHardPushSpot(ux, uz, u.Radius);
                        bool canO = wO > 0f && IsValidHardPushSpot(ox, oz, o.Radius);

                        if (canU && canO)
                        {
                            u.X = ux; u.Z = uz;
                            o.X = ox; o.Z = oz;
                            _hardColTouchedStamp[i] = stamp;
                            _hardColTouchedStamp[j] = stamp;
                            if (_hardColDirtyStamp[i] != passStamp) { _hardColDirtyStamp[i] = passStamp; nextDirty.Add(i); }
                            if (_hardColDirtyStamp[j] != passStamp) { _hardColDirtyStamp[j] = passStamp; nextDirty.Add(j); }
                        }
                        else if (canU)
                        {
                            float uxFull = Math.Clamp(u.X - nx * overlap, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                            float uzFull = Math.Clamp(u.Z - nz * overlap, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                            if (IsValidHardPushSpot(uxFull, uzFull, u.Radius))
                            {
                                u.X = uxFull; u.Z = uzFull;
                            }
                            else
                            {
                                u.X = ux; u.Z = uz;
                            }
                            _hardColTouchedStamp[i] = stamp;
                            if (_hardColDirtyStamp[i] != passStamp) { _hardColDirtyStamp[i] = passStamp; nextDirty.Add(i); }
                        }
                        else if (canO)
                        {
                            float oxFull = Math.Clamp(o.X + nx * overlap, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                            float ozFull = Math.Clamp(o.Z + nz * overlap, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                            if (IsValidHardPushSpot(oxFull, ozFull, o.Radius))
                            {
                                o.X = oxFull; o.Z = ozFull;
                            }
                            else
                            {
                                o.X = ox; o.Z = oz;
                            }
                            _hardColTouchedStamp[j] = stamp;
                            if (_hardColDirtyStamp[j] != passStamp) { _hardColDirtyStamp[j] = passStamp; nextDirty.Add(j); }
                        }
                    }
                }

                if (nextDirty.Count == 0) break;
                var tmp = currDirty;
                currDirty = nextDirty;
                nextDirty = tmp;
            }

            for (int i = 0; i < uCount; i++)
            {
                if (_hardColTouchedStamp[i] != stamp) continue;
                var u = Units[i];
                ResolveSolidBuildingCollision(u);
                ResolveSolidResourceCollision(u);
                u.Y = Map.SampleHeight(u.X, u.Z);
            }
        }

        private void ResolveSolidBuildingCollision(UnitEntity u)
        {
            if (IsUnitFlying(u) || u.GarrisonedInId >= 0) return;
            int skipGarrisonId = u.Order.Kind == OrderKind.Garrison ? u.Order.TargetId : -1;
            bool pushed = false;

            for (int pass = 0; pass < 3; pass++)
            {
                bool passHit = false;
                for (int bi = 0; bi < Buildings.Count; bi++)
                {
                    var b = Buildings[bi];
                    if (b.Hp <= 0f || b.Id == skipGarrisonId || b.Kind == BuildingKind.Farm) continue;
                    if (b.Kind == BuildingKind.Gate && b.IsConstructed && !b.GateLocked) continue;

                    GetBuildingObbHalfExtents(b, out float hw, out float hd);
                    float pad = u.Radius + 0.24f;
                    float bdx = u.X - b.X;
                    float bdz = u.Z - b.Z;
                    // Fast broadphase rejection
                    float maxBound = MathF.Max(hw, hd) * 1.42f + pad;
                    if (MathF.Abs(bdx) > maxBound || MathF.Abs(bdz) > maxBound) continue;

                    float cosR = MathF.Cos(b.Rotation);
                    float sinR = MathF.Sin(b.Rotation);
                    float lx = bdx * cosR - bdz * sinR;
                    float lz = bdx * sinR + bdz * cosR;

                    float cx = Math.Clamp(lx, -hw, hw);
                    float cz = Math.Clamp(lz, -hd, hd);
                    float ox = lx - cx;
                    float oz = lz - cz;
                    float dSq = ox * ox + oz * oz;
                    if (dSq >= pad * pad) continue;

                    float targetLx, targetLz;
                    if (dSq > 1e-6f)
                    {
                        float d = MathF.Sqrt(dSq);
                        targetLx = cx + (ox / d) * pad;
                        targetLz = cz + (oz / d) * pad;
                    }
                    else
                    {
                        // Unit center is inside the OBB — eject out the shallowest side cleanly!
                        float penX = hw - MathF.Abs(lx);
                        float penZ = hd - MathF.Abs(lz);
                        if (penX < penZ)
                        {
                            targetLx = (lx >= 0f ? hw + pad : -(hw + pad));
                            targetLz = lz;
                        }
                        else
                        {
                            targetLx = lx;
                            targetLz = (lz >= 0f ? hd + pad : -(hd + pad));
                        }
                    }

                    // Rotate local resolved point back into world space
                    float wx = b.X + targetLx * cosR + targetLz * sinR;
                    float wz = b.Z - targetLx * sinR + targetLz * cosR;
                    u.X = Math.Clamp(wx, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    u.Z = Math.Clamp(wz, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    passHit = true;
                    pushed = true;
                }
                if (!passHit) break;
            }

            // If boxed in between adjacent buildings or pushed onto a blocked nav cell, eject cleanly to nearest walkable clear cell!
            if (pushed && (!IsSpotClearOfSolidBuildings(u.X, u.Z, u.Radius + 0.20f) || !Nav.IsWorldWalkable(u.X, u.Z)))
            {
                if (TryFindClearNonBuildingSpot(u.X, u.Z, u.Radius, 0.55f, out float cx, out float cz))
                {
                    u.X = cx;
                    u.Z = cz;
                }
                else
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
        }

        private void ResolveSolidResourceCollision(UnitEntity u)
        {
            if (IsUnitFlying(u) || u.GarrisonedInId >= 0) return;
            int skipGatherId = u.Order.Kind == OrderKind.Gather ? u.Order.TargetId : -1;

            _resourceSpatial.QueryRadius(u.X, u.Z, 3.6f, Resources, _resScratch);
            if (_resScratch.Count == 0) return;

            int rCount = Resources.Count;
            for (int pass = 0; pass < 2; pass++)
            {
                bool passHit = false;
                for (int k = 0; k < _resScratch.Count; k++)
                {
                    int rIdx = _resScratch[k];
                    if ((uint)rIdx >= (uint)rCount) continue;
                    var r = Resources[rIdx];
                    if (r.Depleted || r.Amount <= 0f || r.Id == skipGatherId || r.Kind == NatureKind.BerryBush || r.Kind == NatureKind.Deer) continue;

                    float resRad = IsTreeKind(r.Kind) ? MathF.Max(0.55f, r.Radius * 0.58f) : (r.Radius * 0.78f);
                    float minDist = resRad + u.Radius + 0.08f;
                    float rdx = u.X - r.X;
                    float rdz = u.Z - r.Z;
                    float distSq = rdx * rdx + rdz * rdz;
                    if (distSq >= minDist * minDist) continue;

                    float dist = MathF.Sqrt(distSq);
                    float nx, nz;
                    if (dist > 1e-4f)
                    {
                        nx = rdx / dist;
                        nz = rdz / dist;
                    }
                    else
                    {
                        float ang = ((unchecked((uint)u.Id * 2654435761u)) % 360u) * (MathF.PI / 180f);
                        nx = MathF.Cos(ang);
                        nz = MathF.Sin(ang);
                    }
                    float candX = Math.Clamp(r.X + nx * minDist, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float candZ = Math.Clamp(r.Z + nz * minDist, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    if (!Map.IsWater(candX, candZ) && IsSpotClearOfSolidBuildings(candX, candZ, u.Radius + 0.15f))
                    {
                        u.X = candX;
                        u.Z = candZ;
                        passHit = true;
                    }
                }
                if (!passHit) break;
            }
        }

        private bool TryFindOpenApproachSlot(
            float targetX, float targetZ, float standRadius, float fromX, float fromZ,
            out float slotX, out float slotZ, int angleOffsetStep = 0, int excludeUnitId = -1)
        {
            float baseAng = MathF.Atan2(fromZ - targetZ, fromX - targetX) + angleOffsetStep * (MathF.PI / 8f);
            float bestScore = float.PositiveInfinity;
            float bestX = targetX;
            float bestZ = targetZ;
            bool found = false;

            float r0 = MathF.Max(0.85f, standRadius);
            float r1 = r0 + 0.55f;

            for (int ring = 0; ring < 2; ring++)
            {
                float r = ring == 0 ? r0 : r1;
                for (int s = 0; s < 16; s++)
                {
                    int signedStep = s == 0 ? 0 : (s % 2 == 1 ? (s + 1) / 2 : -(s / 2));
                    float ang = baseAng + signedStep * (MathF.PI / 8f);
                    float cx = Math.Clamp(targetX + MathF.Cos(ang) * r, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float cz = Math.Clamp(targetZ + MathF.Sin(ang) * r, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);

                    if (!Nav.IsWorldWalkable(cx, cz) || !IsSpotClearOfSolidBuildings(cx, cz, 0.50f))
                        continue;

                    // Crowding penalty spreads villagers naturally around trees, mines, enterprises & dropoffs
                    int nearbyCount = 0;
                    _spatial.QueryRadius(cx, cz, 1.05f, Units, _spatialScratch);
                    int uCount = Units.Count;
                    for (int k = 0; k < _spatialScratch.Count; k++)
                    {
                        int idx = _spatialScratch[k];
                        if ((uint)idx >= (uint)uCount) continue;
                        var o = Units[idx];
                        if (o.Id != excludeUnitId && o.Hp > 0f && o.GarrisonedInId < 0)
                            nearbyCount++;
                    }

                    float distFrom = Hypot(cx - fromX, cz - fromZ);
                    float score = distFrom + ring * 1.4f + Math.Abs(signedStep) * 0.35f + nearbyCount * 3.8f;
                    if (score < bestScore)
                    {
                        bestScore = score;
                        bestX = cx;
                        bestZ = cz;
                        found = true;
                    }
                }
                if (found && bestScore < 20f) break;
            }

            if (found)
            {
                slotX = bestX;
                slotZ = bestZ;
                return true;
            }

            var tCell = Map.WorldToCell(targetX, targetZ);
            var fCell = Map.WorldToCell(fromX, fromZ);
            if (Nav.TryFindNearestWalkableCellToward(tCell.cx, tCell.cz, fCell.cx, fCell.cz, out int wcx, out int wcz, 12))
            {
                var w = Map.CellToWorld(wcx, wcz);
                slotX = Math.Clamp(w.X, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                slotZ = Math.Clamp(w.Z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                return true;
            }

            slotX = targetX;
            slotZ = targetZ;
            return false;
        }

        private void AssignApproachPath(UnitEntity u, float targetX, float targetZ, float standRadius, bool forceNow, int angleOffsetStep = 0)
        {
            if (IsUnitFlying(u))
            {
                AssignUnitPath(u, targetX, targetZ, forceNow);
                return;
            }
            if (TryFindOpenApproachSlot(targetX, targetZ, standRadius, u.X, u.Z, out float sx, out float sz, angleOffsetStep, u.Id))
                AssignUnitPath(u, sx, sz, forceNow);
            else
                AssignUnitPath(u, targetX, targetZ, forceNow);
        }

        private void HandleUnreachableApproachTick(UnitEntity u, float dt)
        {
            float stuck = (_unitStuckTimers.TryGetValue(u.Id, out float s0) ? s0 : 0f) + dt;
            _unitStuckTimers[u.Id] = stuck;
            int stage = _unitStuckCount.TryGetValue(u.Id, out int sc) ? sc : 0;

            if (stage == 0 && stuck >= 0.45f)
            {
                _unitStuckCount[u.Id] = 1;
                int altAngle = (u.Id % 2 == 0) ? 3 : -3;
                AssignTargetApproachPath(u, true, altAngle);
            }
            else if (stage == 1 && stuck >= 1.05f)
            {
                _unitStuckCount[u.Id] = 2;
                AssignTargetApproachPath(u, true, 8);
            }
            else if (stage >= 2 && stuck >= 1.65f)
            {
                _unitStuckTimers[u.Id] = 0f;
                _unitStuckCount[u.Id] = 0;
                _unitProgressCheck[u.Id] = (u.X, u.Z, ElapsedSeconds);

                if (u.Order.Kind == OrderKind.Gather)
                {
                    _unitBlockedNodes[(u.Id, u.Order.TargetId)] = ElapsedSeconds + 8.0f;
                    var desiredKind = u.HasTargetGatherKind ? u.TargetGatherKind : ResourceKind.Wood;
                    if (desiredKind == ResourceKind.Food)
                    {
                        ReassignVillagerAfterFarmDepleted(u, u.Order.TargetId);
                        return;
                    }
                    var altNode = FindNearestResourceNodeForUnit(u, desiredKind, false);
                    if (altNode != null)
                        AssignGatherNode(u, altNode);
                    else
                        u.Order = new UnitOrder { Kind = OrderKind.Idle };
                }
                else if (u.Order.Kind == OrderKind.ReturnResource)
                {
                    var drop = FindNearestDropoff(u.Team, u.CarryKind, u.X, u.Z);
                    if (drop != null)
                        AssignApproachPath(u, drop.X, drop.Z, drop.Radius + u.Radius + 0.85f, true, 5);
                }
                else if (u.Order.Kind == OrderKind.Build || u.Order.Kind == OrderKind.Repair)
                {
                    if (_buildingById.TryGetValue(u.Order.TargetId, out var tb) && tb.Hp > 0f)
                        AssignApproachPath(u, tb.X, tb.Z, tb.Radius * 1.15f + u.Radius + 0.70f, true, 5);
                }
            }
        }

        private void AssignTargetApproachPath(UnitEntity u, bool forceNow, int angleOffsetStep)
        {
            if (u.Order.Kind == OrderKind.Gather)
            {
                if (_buildingById.TryGetValue(u.Order.TargetId, out var gb) && gb.Hp > 0f)
                {
                    float sr = gb.Kind == BuildingKind.Farm ? 1.15f : (gb.Radius + u.Radius + 0.65f);
                    AssignApproachPath(u, gb.X, gb.Z, sr, forceNow, angleOffsetStep);
                    return;
                }
                if (_resourceById.TryGetValue(u.Order.TargetId, out var rn) && !rn.Depleted)
                {
                    float sr = rn.Kind == NatureKind.BerryBush ? 0.82f : rn.Kind == NatureKind.Deer ? 1.02f : (rn.Radius + u.Radius + 0.45f);
                    AssignApproachPath(u, rn.X, rn.Z, sr, forceNow, angleOffsetStep);
                    return;
                }
            }
            else if (u.Order.Kind == OrderKind.ReturnResource || u.Order.Kind == OrderKind.Build ||
                     u.Order.Kind == OrderKind.Repair || u.Order.Kind == OrderKind.AttackBuilding)
            {
                if (_buildingById.TryGetValue(u.Order.TargetId, out var b) && b.Hp > 0f)
                {
                    AssignApproachPath(u, b.X, b.Z, b.Radius * 1.15f + u.Radius + 0.65f, forceNow, angleOffsetStep);
                    return;
                }
            }

            var finalGoal = u.Order.HasTargetPos ? u.Order.TargetPos
                : (u.Waypoints.Count > 0 ? u.Waypoints[u.Waypoints.Count - 1] : new Vec2(u.X, u.Z));
            AssignUnitPath(u, finalGoal.X, finalGoal.Z, forceNow);
        }

        private bool IsNodeBlockedForUnit(int unitId, int nodeId)
        {
            if (_unitBlockedNodes.TryGetValue((unitId, nodeId), out float until))
            {
                if (until > ElapsedSeconds) return true;
                _unitBlockedNodes.Remove((unitId, nodeId));
            }
            return false;
        }

        private ResourceNode? FindNearestResourceNodeForUnit(UnitEntity u, ResourceKind kind, bool fallbackAny, float maxDist = 36.0f)
        {
            ResourceNode? bestOpen = null;
            float bestOpenDist = maxDist;
            ResourceNode? bestAny = null;
            float bestAnyDist = maxDist;

            for (int i = 0; i < Resources.Count; i++)
            {
                var r = Resources[i];
                if (r.Depleted || r.Amount <= 0f || r.ResourceKind != kind) continue;
                if (IsNodeBlockedForUnit(u.Id, r.Id)) continue;

                float d = Hypot(r.X - u.X, r.Z - u.Z);
                if (d > maxDist) continue;
                if (d < bestAnyDist) { bestAnyDist = d; bestAny = r; }

                // Prefer nodes with open walkable perimeter so villagers harvest forests from outside-in!
                if (d < bestOpenDist)
                {
                    float sr = r.Kind == NatureKind.BerryBush ? 0.82f : r.Kind == NatureKind.Deer ? 1.02f : (r.Radius + u.Radius + 0.45f);
                    if (Nav.HasWalkablePerimeter(r.X, r.Z, sr))
                    {
                        bestOpenDist = d;
                        bestOpen = r;
                    }
                }
            }

            if (bestOpen != null) return bestOpen;
            if (bestAny != null) return bestAny;
            if (!fallbackAny) return null;

            bestAnyDist = maxDist;
            for (int i = 0; i < Resources.Count; i++)
            {
                var r = Resources[i];
                if (r.Depleted || r.Amount <= 0f) continue;
                if (IsNodeBlockedForUnit(u.Id, r.Id)) continue;
                float d = Hypot(r.X - u.X, r.Z - u.Z);
                if (d > maxDist) continue;
                if (d < bestAnyDist) { bestAnyDist = d; bestAny = r; }
            }
            return bestAny;
        }

        /// <summary>
        /// Peaceful villagers ONLY play work animations (Farm/Mine/Chop/Forage) when physically standing
        /// right next to an actual Farm, Gold/Stone deposit, Tree, or BerryBush — NEVER digging thin air!
        /// </summary>
        private (UnitAnimState anim, VillagerTool tool) PickAuthenticPeasantIdleActivity(UnitEntity u)
        {
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Hp <= 0f || !b.IsConstructed || b.Kind != BuildingKind.Farm) continue;
                if (Hypot(b.X - u.X, b.Z - u.Z) <= b.Radius + 0.65f)
                {
                    u.Rotation = MathF.Atan2(b.X - u.X, b.Z - u.Z);
                    return (UnitAnimState.Farm, VillagerTool.Hoe);
                }
            }

            _resourceSpatial.QueryRadius(u.X, u.Z, 3.2f, Resources, _resScratch);
            int resCount = Resources.Count;
            for (int k = 0; k < _resScratch.Count; k++)
            {
                int idx = _resScratch[k];
                if ((uint)idx >= (uint)resCount) continue;
                var r = Resources[idx];
                if (r.Depleted || r.Amount <= 0.05f) continue;
                float d = Hypot(r.X - u.X, r.Z - u.Z);
                if ((r.Kind == NatureKind.GoldMine || r.Kind == NatureKind.StoneMine) && d <= r.Radius + 1.6f)
                {
                    u.Rotation = MathF.Atan2(r.X - u.X, r.Z - u.Z);
                    return (UnitAnimState.Mine, VillagerTool.Pick);
                }
                if (IsTreeKind(r.Kind) && d <= 2.2f)
                {
                    u.Rotation = MathF.Atan2(r.X - u.X, r.Z - u.Z);
                    return (UnitAnimState.Chop, VillagerTool.Axe);
                }
                if (r.Kind == NatureKind.BerryBush && d <= 2.0f)
                {
                    u.Rotation = MathF.Atan2(r.X - u.X, r.Z - u.Z);
                    return (UnitAnimState.Forage, VillagerTool.Basket);
                }
            }

            return (UnitAnimState.Idle, VillagerTool.None);
        }

        private void UpdatePeasantAmbientIdle(UnitEntity u, float dt)
        {
            if (u.IsCaptiveTied)
            {
                u.Vx = 0f; u.Vz = 0f;
                u.AnimState = UnitAnimState.Idle;
                u.GatherTool = VillagerTool.None;
                return;
            }
            if (!u.HasHomePos)
            {
                u.HasHomePos = true;
                u.HomePos = new Vec2(u.X, u.Z);
            }
            ResolveSolidBuildingCollision(u);

            if (!_peasantAmbientTimers.TryGetValue(u.Id, out float timer))
            {
                timer = 1.4f + _rng.NextFloat() * 4.8f;
                var (initAnim, _) = PickAuthenticPeasantIdleActivity(u);
                _peasantIdleTask[u.Id] = initAnim;
            }

            timer -= dt;
            if (timer > 0f)
            {
                _peasantAmbientTimers[u.Id] = timer;
                var (authAnim, authTool) = PickAuthenticPeasantIdleActivity(u);
                _peasantIdleTask[u.Id] = authAnim;
                u.AnimState = authAnim;
                u.GatherTool = authTool;
                return;
            }

            // Pick a peaceful stroll destination 2.5-6.5m around HomePos strictly clear of houses/mills
            // and route around buildings using A* pathfinding!
            _peasantAmbientTimers[u.Id] = 4.0f + _rng.NextFloat() * 5.0f;

            // 40% chance: stroll over to an authentic nearby Farm within 9m of HomePos if one exists
            if (_rng.NextFloat() < 0.40f)
            {
                for (int i = 0; i < Buildings.Count; i++)
                {
                    var b = Buildings[i];
                    if (b.Hp <= 0f || !b.IsConstructed || b.Kind != BuildingKind.Farm) continue;
                    if (Hypot(b.X - u.HomePos.X, b.Z - u.HomePos.Z) > 9.5f) continue;
                    float angF = _rng.NextFloat() * MathF.PI * 2f;
                    float tx = Math.Clamp(b.X + MathF.Cos(angF) * (b.Radius * 0.65f), -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                    float tz = Math.Clamp(b.Z + MathF.Sin(angF) * (b.Radius * 0.65f), -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                    if (Nav.IsWorldWalkable(tx, tz) && Hypot(tx - u.X, tz - u.Z) >= 1.2f)
                    {
                        u.GatherTool = VillagerTool.None;
                        _unitStuckTimers[u.Id] = 0f;
                        u.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = new Vec2(tx, tz), TargetId = -1 };
                        AssignUnitPath(u, tx, tz, false);
                        if (u.Waypoints.Count == 0) u.Waypoints.Add(new Vec2(tx, tz));
                        return;
                    }
                }
            }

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

            // Stand peacefully if surrounded (never pantomime farming thin air!)
            var (fallbackAnim, fallbackTool) = PickAuthenticPeasantIdleActivity(u);
            u.AnimState = fallbackAnim;
            u.GatherTool = fallbackTool;
        }

        private bool HasVillagerThreatNearby(UnitEntity v, float radius, out float threatX, out float threatZ)
        {
            threatX = v.X;
            threatZ = v.Z;
            float bestD2 = radius * radius;
            bool found = false;

            _spatial.QueryRadius(v.X, v.Z, radius, Units, _retaliateScratch);
            int uCount = Units.Count;
            for (int k = 0; k < _retaliateScratch.Count; k++)
            {
                int idx = _retaliateScratch[k];
                if ((uint)idx >= (uint)uCount) continue;
                var cand = Units[idx];
                if (cand.Hp <= 0f || cand.GarrisonedInId >= 0 || cand.StealthTimer > 0f || IsTrojanDisguised(cand) || cand.Team == v.Team) continue;
                if (cand.Team == TeamConstants.NeutralPeasants || cand.Team == TeamConstants.NeutralEdoia || cand.Team == TeamConstants.NeutralQuest) continue;
                if (!AreTeamsHostile(v.Team, cand.Team)) continue;
                if (cand.Kind == UnitKind.Villager && cand.Order.Kind != OrderKind.AttackUnit) continue;
                if (GameData.GetUnit(cand.Kind).Attack <= 0f) continue;
                float dx = cand.X - v.X, dz = cand.Z - v.Z;
                float d2 = dx * dx + dz * dz;
                if (d2 < bestD2)
                {
                    bestD2 = d2;
                    threatX = cand.X;
                    threatZ = cand.Z;
                    found = true;
                }
            }

            for (int i = 0; i < Animals.Count; i++)
            {
                var a = Animals[i];
                if (a.Dead || !a.IsHostile) continue;
                float dx = a.X - v.X, dz = a.Z - v.Z;
                float d2 = dx * dx + dz * dz;
                if (d2 < bestD2)
                {
                    bestD2 = d2;
                    threatX = a.X;
                    threatZ = a.Z;
                    found = true;
                }
            }

            return found;
        }

        private void TriggerVillagerSelfPreservation(UnitEntity v, float threatX, float threatZ)
        {
            if (v.Kind != UnitKind.Villager || v.Hp <= 0f || v.GarrisonedInId >= 0 || SunmoPeaceTimer > 0f) return;
            if (v.ManualOrderGraceTimer > 0f) return;

            // Remember what the villager was gathering so they can smoothly return once safe
            SaveVillagerPreFleeWork(v);
            v.FleeTimer = 3.6f;
            v.GatherTool = VillagerTool.None;
            v.IsAutoAcquireOrder = false;
            CancelPendingAttack(v);

            float thDx = v.X - threatX;
            float thDz = v.Z - threatZ;
            float thDist = Hypot(thDx, thDz);
            float awayX = thDist > 0.05f ? thDx / thDist : MathF.Sin(v.Rotation);
            float awayZ = thDist > 0.05f ? thDz / thDist : MathF.Cos(v.Rotation);

            // 1. Look for nearest friendly defensive shelter (TC / Castle / WatchTower) within 28m
            BuildingEntity? bestShelter = null;
            float bestShelterDist = 28.0f;
            BuildingEntity? homeTc = null;
            float bestTcDist = float.PositiveInfinity;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team != v.Team || b.Hp <= 0f || !b.IsConstructed) continue;
                float d = Hypot(b.X - v.X, b.Z - v.Z);
                if (b.Kind == BuildingKind.TownCenter && d < bestTcDist) { bestTcDist = d; homeTc = b; }
                if (b.Kind == BuildingKind.TownCenter || b.Kind == BuildingKind.Castle || b.Kind == BuildingKind.WatchTower)
                {
                    var bs = GameData.GetBuilding(b.Kind);
                    if (d <= 24.0f && d < bestShelterDist && b.GarrisonedUnitIds.Count < bs.GarrisonCap)
                    {
                        bestShelterDist = d;
                        bestShelter = b;
                    }
                }
            }

            // If a defensive shelter is nearby: duck inside if threat is right behind us at the door & we're hurt,
            // otherwise sprint to its safe arrow-covered side!
            if (bestShelter != null)
            {
                if (thDist < 5.5f && bestShelterDist <= bestShelter.Radius + v.Radius + 2.2f && v.Hp < v.MaxHp * 0.65f)
                {
                    v.GarrisonedInId = bestShelter.Id;
                    if (!bestShelter.GarrisonedUnitIds.Contains(v.Id))
                        bestShelter.GarrisonedUnitIds.Add(v.Id);
                    v.Selected = false;
                    v.Vx = 0f; v.Vz = 0f;
                    v.Waypoints.Clear();
                    v.Order = new UnitOrder { Kind = OrderKind.Idle };
                    return;
                }

                // Compute safe side of the shelter away from the threat
                float sdx = bestShelter.X - threatX;
                float sdz = bestShelter.Z - threatZ;
                float sLen = Hypot(sdx, sdz);
                float safeDirX = sLen > 0.1f ? sdx / sLen : awayX;
                float safeDirZ = sLen > 0.1f ? sdz / sLen : awayZ;
                float safeDist = bestShelter.Radius + v.Radius + 1.55f;
                float sx = Math.Clamp(bestShelter.X + safeDirX * safeDist, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                float sz = Math.Clamp(bestShelter.Z + safeDirZ * safeDist, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);

                // Make sure fleeing toward shelter actually moves away from threat (or doesn't run straight into threat!)
                if (Hypot(sx - threatX, sz - threatZ) >= thDist + 2.0f &&
                    Nav.IsWorldWalkable(sx, sz) && IsSpotClearOfSolidBuildings(sx, sz, v.Radius + 0.35f))
                {
                    v.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = new Vec2(sx, sz), TargetId = -1 };
                    AssignUnitPath(v, sx, sz, true);
                    return;
                }
            }

            // 2. Compute clean walkable retreat point 13..16m away along normalize(awayFromThreat * 0.65 + towardHomeTc * 0.35)
            float dirX = awayX;
            float dirZ = awayZ;
            if (homeTc != null)
            {
                float hdx = homeTc.X - v.X;
                float hdz = homeTc.Z - v.Z;
                float hLen = Hypot(hdx, hdz);
                if (hLen > 1.0f)
                {
                    dirX = awayX * 0.65f + (hdx / hLen) * 0.35f;
                    dirZ = awayZ * 0.65f + (hdz / hLen) * 0.35f;
                    float nLen = Hypot(dirX, dirZ);
                    if (nLen > 0.05f) { dirX /= nLen; dirZ /= nLen; }
                    else { dirX = awayX; dirZ = awayZ; }
                }
            }

            float baseAng = MathF.Atan2(dirZ, dirX);
            float[] radii = { 15.0f, 13.0f, 10.0f };
            for (int ri = 0; ri < radii.Length; ri++)
            {
                float rad = radii[ri];
                for (int attempt = 0; attempt < 9; attempt++)
                {
                    float ang = baseAng + (attempt == 0 ? 0f : (attempt % 2 == 1 ? 0.38f : -0.38f) * ((attempt + 1) / 2));
                    float fx = Math.Clamp(v.X + MathF.Cos(ang) * rad, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                    float fz = Math.Clamp(v.Z + MathF.Sin(ang) * rad, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                    if (!Nav.IsWorldWalkable(fx, fz) || !IsSpotClearOfSolidBuildings(fx, fz, 1.2f)) continue;
                    v.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = new Vec2(fx, fz), TargetId = -1 };
                    AssignUnitPath(v, fx, fz, true);
                    if (v.Waypoints.Count == 0) v.Waypoints.Add(new Vec2(fx, fz));
                    return;
                }
            }
        }

        private void TriggerPeasantFlee(UnitEntity peasant, int attackerTeam)
        {
            if (peasant.Hp <= 0f || peasant.IsCaptiveTied || peasant.FleeTimer > 1.2f) return;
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
                allowNeutralShumon: false, prioritizeCombat: true, canTargetTrojan: u.Kind == UnitKind.DemonSuuiba);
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
                u.HasFinalFacing = false;
                u.FormationMoveSpeedCap = 0f;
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
                u.HasFinalFacing = false;
                u.FormationMoveSpeedCap = 0f;
                u.Order = new UnitOrder { Kind = OrderKind.AttackBuilding, TargetId = enemyBldg.Id, HasTargetPos = true, TargetPos = new Vec2(enemyBldg.X, enemyBldg.Z) };
                if (u.Stance != Stance.StandGround) AssignUnitPath(u, enemyBldg.X, enemyBldg.Z, false);
                return true;
            }
            return false;
        }

        private void ProcessAttackUnitOrder(UnitEntity u, UnitStats stats, float dt)
        {
            bool allowCartTarget = u.Kind == UnitKind.RamBombCart;
            bool partnerAttackAllowed = false;
            bool validTarget = _unitById.TryGetValue(u.Order.TargetId, out var target) &&
                               target.Hp > 0f && target.GarrisonedInId < 0 &&
                               (target.StealthTimer <= 0f || target.Team == u.Team) &&
                               !IsTrojanDisguisedFor(target, u.Kind);
            if (validTarget)
            {
                bool alliedTgt = target!.Team != u.Team && AreTeamsAllied(u.Team, target.Team);
                if (alliedTgt)
                {
                    partnerAttackAllowed = Config.DiplomacyMode && u.Order.AllowPartnerAttack && !u.IsAutoAcquireOrder;
                    validTarget = partnerAttackAllowed;
                }
                else if (allowCartTarget)
                {
                    validTarget = target.Team != TeamConstants.NeutralEdoia && target.Team != TeamConstants.NeutralQuest;
                }
                else
                {
                    validTarget = AreTeamsHostile(u.Team, target.Team);
                }
            }
            if (SunmoPeaceTimer > 0f || !validTarget || target == null)
            {
                CancelPendingAttack(u);
                u.IsAutoAcquireOrder = false;
                if (TryAdvanceQueuedOrder(u)) return;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                if (SunmoPeaceTimer <= 0f && u.Kind != UnitKind.Villager && stats.Attack > 0f)
                    TryAutoAcquireTarget(u, stats);
                return;
            }
            if (IsAirborneUnit(target) && IsMeleeOnlyAttacker(u.Kind))
            {
                CancelPendingAttack(u);
                u.IsAutoAcquireOrder = false;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            if (u.Kind == UnitKind.DemonAkuryo && !u.PossessionUsed &&
                target.BeingPossessedById >= 0 && target.BeingPossessedById != u.Id)
            {
                CancelPendingAttack(u);
                u.IsAutoAcquireOrder = false;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }

            // Auto-acquired targets respect leash distance around GuardPos so armies never chase across the map,
            // while provoked units (shot by archers/fireballs) extend leash up to 26-30m to prevent ranged cheesing!
            if (u.IsAutoAcquireOrder && u.HasGuardPos && u.Stance != Stance.StandGround)
            {
                float leash = u.ProvokedTimer > 0f
                    ? (u.Team == TeamConstants.NeutralShumon ? 30.0f : 26.0f)
                    : (u.Stance == Stance.Defensive ? 10f : 15f);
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

            // Trojan Ram Bomb Cart: walks up to target unit and detonates cleanly!
            if (u.Kind == UnitKind.RamBombCart)
            {
                if (dist <= target.Radius + u.Radius + 1.25f)
                {
                    DetonateRamBombCart(u);
                    return;
                }
                if (u.Waypoints.Count == 0 || (Tick + u.Id) % 8 == 0)
                    AssignUnitPath(u, target.X, target.Z, false);
                MoveAlongWaypoints(u, stats, dt);
                return;
            }

            // Demon Akuryo 1-time 0.72s possession dive initiation within 4.8m!
            if (CanAkuryoPossess(u, target) && dist <= 4.8f)
            {
                StartAkuryoPossessionDive(u, target);
                return;
            }

            // Shinobi / Iga Jonin Smoke Dash gap closer (strictly walkable & clear of solid buildings!)
            if ((u.Kind == UnitKind.Shinobi || u.Kind == UnitKind.IgaJonin) && u.SmokeDashCooldown <= 0f && dist > 6.5f && dist < 13.5f)
            {
                float cd = Players[u.Team].Civ == CivId.Iga ? 7.8f : 12.0f;
                u.SmokeDashCooldown = cd;
                float dx = (target.X - u.X) / dist;
                float dz = (target.Z - u.Z) / dist;
                float nx = Math.Clamp(u.X + dx * 4.5f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                float nz = Math.Clamp(u.Z + dz * 4.5f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                if (Nav.IsWorldWalkable(nx, nz) && IsSpotClearOfSolidBuildings(nx, nz, u.Radius + 0.24f))
                {
                    u.X = nx; u.Z = nz;
                    ResolveSolidBuildingCollision(u);
                }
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
                    if (AreTeamsAllied(u.Team, ally.Team) && ally.Hp > 0f) ally.BuffTimer = MathF.Max(ally.BuffTimer, 8f);
                }
                EmitEvent(SimEventType.WarCry, u.Team, u.X, u.Y + 1.5f, u.Z, u.Id);
            }

            // Takeda Akazonae Firebomb throw while closing in (3.4m..11.8m) against enemy ground units!
            if (u.Kind == UnitKind.TakedaAkazonae && u.FireBombCooldown <= 0f && u.PendingAttackTimer <= 0f &&
                !IsAirborneUnit(target) && dist >= 3.4f && dist <= 11.8f)
            {
                u.Vx = 0f;
                u.Vz = 0f;
                u.Rotation = MathF.Atan2(target.X - u.X, target.Z - u.Z);
                u.PendingBombThrow = true;
                u.PendingAttackDuration = 0.46f;
                u.PendingAttackTimer = 0.46f;
                u.PendingAttackTargetId = target.Id;
                u.PendingAttackTargetType = PendingTargetType.Unit;
                u.AnimState = UnitAnimState.ThrowBomb;
                u.AnimTime = 0f;
                u.FireBombCooldown = 11.0f;
                return;
            }

            // Give melee fighters comfortable crowd-reach padding in brawls, while closing tighter on moving
            // retreating targets so windups never whiff behind a fleeing enemy!
            bool isMelee = IsMeleeOnlyAttacker(u.Kind);
            bool targetRetreating = isMelee && (target.Vx * target.Vx + target.Vz * target.Vz) > 0.25f;
            float meleeEngagePad = isMelee ? (targetRetreating ? (u.Radius * 0.55f) : (u.Radius + 0.50f)) : 0f;
            float range = GetEffectiveUnitRange(u) + target.Radius + meleeEngagePad;

            // Prevent MinRange deadlock (e.g. Ozutsu Dragon Cannon inside 5m): step back instead of marching INTO target!
            if (stats.MinRange > 0f && dist < stats.MinRange)
            {
                float backDist = stats.MinRange + 2.0f;
                float awayX = dist > 0.05f ? (u.X - target.X) / dist : -MathF.Sin(u.Rotation);
                float awayZ = dist > 0.05f ? (u.Z - target.Z) / dist : -MathF.Cos(u.Rotation);
                float rx = Math.Clamp(target.X + awayX * backDist, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                float rz = Math.Clamp(target.Z + awayZ * backDist, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
                if (u.Stance != Stance.StandGround && Nav.IsWorldWalkable(rx, rz))
                {
                    if (u.Waypoints.Count == 0 || (Tick + u.Id) % 8 == 0)
                        AssignUnitPath(u, rx, rz, false);
                    MoveAlongWaypoints(u, stats, dt);
                    return;
                }
                // Backed into wall/water or StandGround: allow defensive shot rather than freezing!
            }

            if (dist <= range)
            {
                u.Vx = 0f; u.Vz = 0f;
                u.Waypoints.Clear();
                if (dist > 0.001f)
                    u.Rotation = MathF.Atan2(target.X - u.X, target.Z - u.Z);
                if (u.AttackCooldown <= 0f)
                    StartAttackWindup(u, stats, target.Id, PendingTargetType.Unit);
                else if (u.AnimState != UnitAnimState.Attack && u.AnimState != UnitAnimState.Attack2)
                    u.AnimState = IsUnitFlying(u) ? UnitAnimState.Fly : UnitAnimState.Idle;
            }
            else if (u.Stance != Stance.StandGround)
            {
                if (isMelee && dist <= range + 3.2f && (IsUnitFlying(u) || Nav.HasWalkableLine(u.X, u.Z, target.X, target.Z)))
                {
                    // Approach the target's melee edge (never march straight through its center!)
                    float stopR = MathF.Max(0.35f, u.Radius + target.Radius * 0.85f);
                    float dirX = dist > 0.001f ? (u.X - target.X) / dist : 0f;
                    float dirZ = dist > 0.001f ? (u.Z - target.Z) / dist : 1f;
                    float edgeX = target.X + dirX * MathF.Min(stopR, dist * 0.5f);
                    float edgeZ = target.Z + dirZ * MathF.Min(stopR, dist * 0.5f);
                    u.Waypoints.Clear();
                    u.Waypoints.Add(new Vec2(edgeX, edgeZ));
                }
                else if (u.Waypoints.Count == 0 || (Tick + u.Id) % 10 == 0)
                {
                    AssignUnitPath(u, target.X, target.Z, false);
                }
                MoveAlongWaypoints(u, stats, dt);
            }
        }

        private void ProcessAttackBuildingOrder(UnitEntity u, UnitStats stats, float dt)
        {
            bool allowCartTarget = u.Kind == UnitKind.RamBombCart;
            bool validBldg = _buildingById.TryGetValue(u.Order.TargetId, out var b) && b.Hp > 0f;
            if (validBldg)
            {
                bool alliedBldg = b!.Team != u.Team && AreTeamsAllied(u.Team, b.Team);
                if (alliedBldg)
                    validBldg = Config.DiplomacyMode && u.Order.AllowPartnerAttack && !u.IsAutoAcquireOrder;
                else if (allowCartTarget)
                    validBldg = b.Team != TeamConstants.NeutralEdoia && b.Team != TeamConstants.NeutralQuest;
                else
                    validBldg = AreTeamsHostile(u.Team, b.Team);
            }
            if (SunmoPeaceTimer > 0f || !validBldg || b == null)
            {
                CancelPendingAttack(u);
                u.IsAutoAcquireOrder = false;
                if (!TryAdvanceQueuedOrder(u))
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            float effRange = GetEffectiveUnitRange(u);
            float dist = Hypot(b.X - u.X, b.Z - u.Z);

            // Trojan Ram Bomb Cart: rolls right against the enemy building and detonates for massive siege blast!
            if (u.Kind == UnitKind.RamBombCart)
            {
                if (ComputeDistanceToBuildingSurface(b, u.X, u.Z) <= u.Radius + 1.45f || dist <= b.Radius + u.Radius + 1.45f)
                {
                    DetonateRamBombCart(u);
                    return;
                }
                if (u.Waypoints.Count == 0)
                    AssignApproachPath(u, b.X, b.Z, b.Radius * 1.1f + u.Radius + 0.55f, false);
                MoveAlongWaypoints(u, stats, dt);
                return;
            }

            // Takeda Akazonae Firebomb throw while closing in (3.8m..12.2m) against enemy buildings!
            if (u.Kind == UnitKind.TakedaAkazonae && u.FireBombCooldown <= 0f && u.PendingAttackTimer <= 0f &&
                dist >= 3.8f && dist <= 12.2f)
            {
                u.Vx = 0f;
                u.Vz = 0f;
                u.Rotation = MathF.Atan2(b.X - u.X, b.Z - u.Z);
                u.PendingBombThrow = true;
                u.PendingAttackDuration = 0.46f;
                u.PendingAttackTimer = 0.46f;
                u.PendingAttackTargetId = b.Id;
                u.PendingAttackTargetType = PendingTargetType.Building;
                u.AnimState = UnitAnimState.ThrowBomb;
                u.AnimTime = 0f;
                u.FireBombCooldown = 11.0f;
                return;
            }

            bool inRange = IsMeleeOnlyAttacker(u.Kind)
                ? (ComputeDistanceToBuildingSurface(b, u.X, u.Z) <= effRange + u.Radius + 0.45f || dist <= effRange + b.Radius)
                : (dist <= effRange + b.Radius);
            if (inRange)
            {
                u.Vx = 0f; u.Vz = 0f;
                u.Rotation = MathF.Atan2(b.X - u.X, b.Z - u.Z);
                if (u.AttackCooldown <= 0f)
                    StartAttackWindup(u, stats, b.Id, PendingTargetType.Building);
            }
            else if (u.Stance != Stance.StandGround)
            {
                if (u.Waypoints.Count == 0)
                    AssignApproachPath(u, b.X, b.Z, b.Radius * 1.15f + u.Radius + 0.65f, false);
                MoveAlongWaypoints(u, stats, dt);
            }
        }

        private void ProcessAttackAnimalOrder(UnitEntity u, UnitStats stats, float dt)
        {
            if (!_animalById.TryGetValue(u.Order.TargetId, out var a) || a.Dead || a.IsSacred)
            {
                if (a != null && a.Dead && a.Kind == NatureKind.Deer && a.CarcassNodeId >= 0 &&
                    u.Kind == UnitKind.Villager &&
                    _resourceById.TryGetValue(a.CarcassNodeId, out var cNode) && !cNode.Depleted && cNode.Amount > 0.05f)
                {
                    u.IsAutoAcquireOrder = false;
                    AssignGatherNode(u, cNode);
                    return;
                }
                u.IsAutoAcquireOrder = false;
                u.GatherTool = VillagerTool.None;
                if (!TryAdvanceQueuedOrder(u))
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            if (u.IsAutoAcquireOrder && u.HasGuardPos && u.Stance != Stance.StandGround)
            {
                float leash = u.ProvokedTimer > 0f ? 26.0f : (u.Stance == Stance.Defensive ? 10f : 15f);
                if (Hypot(u.X - u.GuardPos.X, u.Z - u.GuardPos.Z) > leash)
                {
                    CancelPendingAttack(u);
                    u.IsAutoAcquireOrder = false;
                    u.GatherTool = VillagerTool.None;
                    u.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = u.GuardPos, TargetId = -1 };
                    AssignUnitPath(u, u.GuardPos.X, u.GuardPos.Z, false);
                    return;
                }
            }
            bool isVillagerDeerHunt = u.Kind == UnitKind.Villager && a.Kind == NatureKind.Deer;
            if (isVillagerDeerHunt)
                u.GatherTool = VillagerTool.Spear;

            float dist = Hypot(a.X - u.X, a.Z - u.Z);
            float range = isVillagerDeerHunt ? (6.8f + a.Radius) : (GetEffectiveUnitRange(u) + a.Radius);
            if (dist <= range)
            {
                u.Vx = 0f; u.Vz = 0f;
                u.Rotation = MathF.Atan2(a.X - u.X, a.Z - u.Z);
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

                // Hard invariant: never allow 2 villagers to farm the same rice field simultaneously!
                for (int oi = 0; oi < Units.Count; oi++)
                {
                    var o = Units[oi];
                    if (o.Id >= u.Id || o.Hp <= 0f || o.GarrisonedInId >= 0) continue;
                    if ((o.Order.Kind == OrderKind.Gather && o.Order.TargetId == farm.Id) ||
                        (o.Order.Kind == OrderKind.ReturnResource && o.LastGatherNodeId == farm.Id))
                    {
                        var altFarm = FindNearestFreeFarm(u.Team, farm.X, farm.Z, 16.0f, farm.Id, u.Id);
                        if (altFarm != null)
                        {
                            u.LastGatherNodeId = altFarm.Id;
                            u.HasTargetGatherKind = true;
                            u.TargetGatherKind = ResourceKind.Food;
                            u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = altFarm.Id, HasTargetPos = true, TargetPos = new Vec2(altFarm.X, altFarm.Z) };
                            AssignApproachPath(u, altFarm.X, altFarm.Z, 1.15f, false);
                        }
                        else
                        {
                            u.Order = new UnitOrder { Kind = OrderKind.Idle };
                        }
                        return;
                    }
                }

                float dist = Hypot(farm.X - u.X, farm.Z - u.Z);
                if (dist > farm.Radius + 1.1f)
                {
                    if (u.Waypoints.Count == 0) AssignApproachPath(u, farm.X, farm.Z, 1.15f, false);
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

            // Check Allied Neutral Enterprise direct gathering (+35% bonus speed & auto-deposit!)
            if (_buildingById.TryGetValue(u.Order.TargetId, out var entBldg) && entBldg.EnterpriseId > 0)
            {
                if (!_enterpriseById.TryGetValue(entBldg.EnterpriseId, out var ent) ||
                    entBldg.Hp <= 0f || ent.Status != 2 || ent.AlliedTeam != u.Team || ent.ResourceRemaining <= 0.05f)
                {
                    if (u.HasCarryKind && u.CarryAmount > 0.05f)
                    {
                        var pDep = Players[u.Team];
                        pDep.Resources.Add(u.CarryKind, u.CarryAmount);
                        pDep.Stats.ResourcesGathered.Add(u.CarryKind, u.CarryAmount);
                        EmitEvent(SimEventType.ResourceDropoff, u.Team, entBldg.X, entBldg.Y + 1.2f, entBldg.Z, u.Id,
                            $"{EnumCodec.ToKey(u.CarryKind)}:{MathF.Round(u.CarryAmount)}");
                        u.CarryAmount = 0f;
                    }
                    if (!TryAdvanceQueuedOrder(u))
                    {
                        var fallback = FindNearestResourceNodeForUnit(u, ent?.YieldKind ?? ResourceKind.Wood, false);
                        if (fallback != null) AssignGatherNode(u, fallback);
                        else u.Order = new UnitOrder { Kind = OrderKind.Idle };
                    }
                    return;
                }

                // Hard invariant: strictly max 2 villagers per enterprise!
                int workerSlot = GetEnterpriseWorkerSlot(ent, u.Id);
                if (workerSlot >= NeutralEnterpriseEntity.MaxWorkersPerEnterprise)
                {
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                    u.Waypoints.Clear();
                    return;
                }

                if (ent.HasWorkSpots)
                {
                    Vec2 wp = GetEnterpriseWorkPos(ent, entBldg, workerSlot);
                    float dSlot = Hypot(wp.X - u.X, wp.Z - u.Z);
                    if (dSlot > 1.35f)
                    {
                        if (u.Waypoints.Count == 0)
                            AssignUnitPath(u, wp.X, wp.Z, false);
                        if (!MoveAlongWaypoints(u, stats, dt))
                            HandleUnreachableApproachTick(u, dt);
                        return;
                    }
                    u.Vx = 0f; u.Vz = 0f;
                    u.Rotation = MathF.Atan2(ent.WorkFacePos.X - u.X, ent.WorkFacePos.Z - u.Z);
                }
                else
                {
                    float dEnt = Hypot(entBldg.X - u.X, entBldg.Z - u.Z);
                    if (dEnt > entBldg.Radius + u.Radius + 1.45f)
                    {
                        if (u.Waypoints.Count == 0)
                            AssignApproachPath(u, entBldg.X, entBldg.Z, entBldg.Radius + u.Radius + 0.65f, false);
                        if (!MoveAlongWaypoints(u, stats, dt))
                            HandleUnreachableApproachTick(u, dt);
                        return;
                    }
                    u.Vx = 0f; u.Vz = 0f;
                    u.Rotation = MathF.Atan2(entBldg.X - u.X, entBldg.Z - u.Z);
                }
                var yieldKind = ent.YieldKind;
                u.LastGatherNodeId = entBldg.Id;
                u.HasTargetGatherKind = true;
                u.TargetGatherKind = yieldKind;
                if (!u.HasCarryKind || u.CarryKind != yieldKind)
                {
                    u.HasCarryKind = true;
                    u.CarryKind = yieldKind;
                    u.CarryAmount = 0f;
                }

                if (ent.Kind == EnterpriseKind.Sawmill) { u.AnimState = UnitAnimState.Chop; u.GatherTool = VillagerTool.Axe; }
                else if (ent.Kind == EnterpriseKind.GoldMine) { u.AnimState = UnitAnimState.Mine; u.GatherTool = VillagerTool.Pick; }
                else { u.AnimState = UnitAnimState.Farm; u.GatherTool = VillagerTool.Hoe; }

                float entRate = ComputeGatherRate(u.Team, yieldKind, ent.Kind == EnterpriseKind.Pasture) * 1.35f;
                float taken = MathF.Min(ent.ResourceRemaining, MathF.Min(entRate * dt, MathF.Max(0f, carryCap - u.CarryAmount)));
                ent.ResourceRemaining = MathF.Max(0f, ent.ResourceRemaining - taken);
                u.CarryAmount += taken;
                u.GatherTimer += dt;
                if (u.GatherTimer >= 1.15f)
                {
                    u.GatherTimer = 0f;
                    var evType = ent.Kind == EnterpriseKind.Sawmill ? SimEventType.WoodChop
                        : ent.Kind == EnterpriseKind.GoldMine ? SimEventType.MineHit : SimEventType.FarmGather;
                    float fx = ent.HasWorkSpots ? ent.WorkFacePos.X : entBldg.X;
                    float fz = ent.HasWorkSpots ? ent.WorkFacePos.Z : entBldg.Z;
                    EmitEvent(evType, u.Team, fx, Map.SampleHeight(fx, fz) + 0.8f, fz, u.Id);
                }

                if (u.CarryAmount >= carryCap - 0.05f || ent.ResourceRemaining <= 0.05f)
                {
                    var p = Players[u.Team];
                    p.Resources.Add(yieldKind, u.CarryAmount);
                    p.Stats.ResourcesGathered.Add(yieldKind, u.CarryAmount);
                    EmitEvent(SimEventType.ResourceDropoff, u.Team, entBldg.X, entBldg.Y + 1.2f, entBldg.Z, u.Id,
                        $"{EnumCodec.ToKey(yieldKind)}:{MathF.Round(u.CarryAmount)}");
                    u.CarryAmount = 0f;

                    if (ent.ResourceRemaining <= 0.05f)
                    {
                        ent.ResourceRemaining = 0f;
                        if (!TryAdvanceQueuedOrder(u))
                        {
                            var next = FindNearestResourceNodeForUnit(u, yieldKind, false);
                            if (next != null) AssignGatherNode(u, next);
                            else u.Order = new UnitOrder { Kind = OrderKind.Idle };
                        }
                    }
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
                var next = FindNearestResourceNodeForUnit(u, u.HasTargetGatherKind ? u.TargetGatherKind : ResourceKind.Wood, false);
                if (next != null) AssignGatherNode(u, next);
                else u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }

            float dNode = Hypot(node.X - u.X, node.Z - u.Z);
            bool isCloseFoodNode = node.Kind == NatureKind.BerryBush || node.Kind == NatureKind.Deer;
            bool alreadyWorkingNode = !isCloseFoodNode && (u.AnimState == UnitAnimState.Chop || u.AnimState == UnitAnimState.Mine);
            float gatherReach = isCloseFoodNode
                ? (node.Radius + u.Radius + 0.35f)
                : (node.Radius + u.Radius + (alreadyWorkingNode ? 1.40f : 1.15f));
            if (dNode > gatherReach)
            {
                if (u.Waypoints.Count == 0)
                {
                    if (isCloseFoodNode)
                    {
                        float standRad = node.Kind == NatureKind.BerryBush ? 0.82f : 1.02f;
                        float angle = (u.Id * 2.39996f) % (MathF.PI * 2f);
                        float sx = Math.Clamp(node.X + MathF.Cos(angle) * standRad, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        float sz = Math.Clamp(node.Z + MathF.Sin(angle) * standRad, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        if (Hypot(sx - u.X, sz - u.Z) < 0.72f)
                        {
                            sx = Math.Clamp(node.X + MathF.Cos(angle) * 0.65f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                            sz = Math.Clamp(node.Z + MathF.Sin(angle) * 0.65f, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        }
                        if (Nav.IsWorldWalkable(sx, sz) && IsSpotClearOfSolidBuildings(sx, sz, u.Radius + 0.15f))
                            AssignUnitPath(u, sx, sz, false);
                        else
                            AssignApproachPath(u, node.X, node.Z, standRad, false);
                    }
                    else
                    {
                        float sr = node.Radius + u.Radius + 0.45f;
                        AssignApproachPath(u, node.X, node.Z, sr, false);
                    }
                }
                if (!MoveAlongWaypoints(u, stats, dt))
                    HandleUnreachableApproachTick(u, dt);
                return;
            }

            u.Vx = 0f; u.Vz = 0f;
            u.Rotation = MathF.Atan2(node.X - u.X, node.Z - u.Z);
            if (u.HasCarryKind && u.CarryKind != node.ResourceKind)
                u.CarryAmount = 0f;
            u.HasCarryKind = true;
            u.CarryKind = node.ResourceKind;

            if (node.Kind == NatureKind.Deer) { u.AnimState = UnitAnimState.Butcher; u.GatherTool = VillagerTool.Knife; }
            else if (node.ResourceKind == ResourceKind.Wood) { u.AnimState = UnitAnimState.Chop; u.GatherTool = VillagerTool.Axe; }
            else if (node.ResourceKind == ResourceKind.Food) { u.AnimState = UnitAnimState.Forage; u.GatherTool = VillagerTool.Basket; }
            else { u.AnimState = UnitAnimState.Mine; u.GatherTool = VillagerTool.Pick; }

            float gatherRate = ComputeGatherRate(u.Team, node.ResourceKind, false);
            if (node.Kind == NatureKind.Deer) gatherRate *= 1.40f;
            float amount = MathF.Min(node.Amount, MathF.Min(gatherRate * dt, MathF.Max(0f, carryCap - u.CarryAmount)));
            node.Amount -= amount;
            u.CarryAmount += amount;

            AnimalEntity? linkedDeer = null;
            if (node.Kind == NatureKind.Deer)
            {
                for (int ai = 0; ai < Animals.Count; ai++)
                {
                    if (Animals[ai].CarcassNodeId == node.Id)
                    {
                        linkedDeer = Animals[ai];
                        linkedDeer.FoodRemaining = MathF.Max(0f, node.Amount);
                        break;
                    }
                }
            }

            u.GatherTimer += dt;
            if (u.GatherTimer >= 1.2f)
            {
                u.GatherTimer = 0f;
                var evType = node.Kind == NatureKind.Deer ? SimEventType.ButcherGather
                    : node.ResourceKind == ResourceKind.Wood ? SimEventType.WoodChop
                    : node.ResourceKind == ResourceKind.Food ? SimEventType.ForageGather : SimEventType.MineHit;
                if (evType == SimEventType.WoodChop)
                {
                    // Pass exact tree node.Id + villager strike origin so the canopy whips away from the axe!
                    string hitOrigin = string.Create(System.Globalization.CultureInfo.InvariantCulture, $"{u.X:F2},{u.Z:F2}");
                    EmitEvent(evType, u.Team, node.X, node.Y + 0.8f, node.Z, node.Id, hitOrigin);
                }
                else if (evType == SimEventType.ButcherGather)
                {
                    EmitEvent(evType, u.Team, node.X, node.Y + 0.6f, node.Z, u.Id, "deer");
                }
                else
                {
                    EmitEvent(evType, u.Team, node.X, node.Y + 0.8f, node.Z, u.Id);
                }
            }

            if (node.Amount <= 0.05f)
            {
                node.Amount = 0f;
                node.Depleted = true;
                if (linkedDeer != null)
                    linkedDeer.FoodRemaining = 0f;
                _navDirty = true;
                if (IsTreeKind(node.Kind))
                    EmitEvent(SimEventType.TreeFell, u.Team, node.X, node.Y, node.Z, node.Id);
            }

            if (u.CarryAmount >= carryCap - 0.05f || node.Depleted)
                SendToDropoff(u);
        }

        private void SendToDropoff(UnitEntity u)
        {
            u.GatherTool = VillagerTool.None;
            var drop = FindNearestDropoff(u.Team, u.CarryKind, u.X, u.Z);
            if (drop == null) { u.Order = new UnitOrder { Kind = OrderKind.Idle }; return; }
            u.Order = new UnitOrder { Kind = OrderKind.ReturnResource, TargetId = drop.Id, HasTargetPos = true, TargetPos = new Vec2(drop.X, drop.Z) };
            AssignApproachPath(u, drop.X, drop.Z, drop.Radius + u.Radius + 0.65f, false);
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
                if (u.Waypoints.Count == 0) AssignApproachPath(u, drop.X, drop.Z, drop.Radius + u.Radius + 0.65f, false);
                if (!MoveAlongWaypoints(u, stats, dt))
                    HandleUnreachableApproachTick(u, dt);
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
                if (_buildingById.TryGetValue(u.LastGatherNodeId, out var prevB) && prevB.Hp > 0f && prevB.IsConstructed)
                {
                    if (prevB.EnterpriseId > 0 && IsAlliedEnterpriseForTeam(prevB.EnterpriseId, u.Team))
                    {
                        u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = prevB.Id, HasTargetPos = true, TargetPos = new Vec2(prevB.X, prevB.Z) };
                        AssignApproachPath(u, prevB.X, prevB.Z, prevB.Radius + u.Radius + 0.65f, false);
                        return;
                    }
                    if (prevB.Kind == BuildingKind.Farm && prevB.FoodRemaining > 0.05f && !IsFarmOccupiedByAnother(prevB.Id, u.Id))
                    {
                        u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = prevB.Id, HasTargetPos = true, TargetPos = new Vec2(prevB.X, prevB.Z) };
                        AssignApproachPath(u, prevB.X, prevB.Z, 1.15f, false);
                        return;
                    }
                }
                if (_resourceById.TryGetValue(u.LastGatherNodeId, out var node) && !node.Depleted && node.Amount > 0f && !IsNodeBlockedForUnit(u.Id, node.Id))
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

            var next = FindNearestResourceNodeForUnit(u, desiredKind, false);
            if (next != null) AssignGatherNode(u, next);
            else u.Order = new UnitOrder { Kind = OrderKind.Idle };
        }

        private void ReassignVillagerAfterFarmDepleted(UnitEntity u, int excludedFarmId)
        {
            if (TryAdvanceQueuedOrder(u)) return;

            var chosenFarm = FindNearestFreeFarm(u.Team, u.X, u.Z, 38.0f, excludedFarmId, u.Id);
            if (chosenFarm != null)
            {
                u.LastGatherNodeId = chosenFarm.Id;
                u.HasTargetGatherKind = true;
                u.TargetGatherKind = ResourceKind.Food;
                u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = chosenFarm.Id, HasTargetPos = true, TargetPos = new Vec2(chosenFarm.X, chosenFarm.Z) };
                AssignApproachPath(u, chosenFarm.X, chosenFarm.Z, 1.15f, false);
                return;
            }

            var nextFood = FindNearestResourceNodeForUnit(u, ResourceKind.Food, false);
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
            if (dist > b.Radius * 1.38f + u.Radius + 1.35f)
            {
                if (u.Waypoints.Count == 0) AssignApproachPath(u, b.X, b.Z, b.Radius * 1.15f + u.Radius + 0.70f, false);
                if (!MoveAlongWaypoints(u, stats, dt))
                    HandleUnreachableApproachTick(u, dt);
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
                // Emit hammer impact at villager's contact edge toward the building so sparks & sawdust erupt right where the hammer strikes!
                float dx = b.X - u.X;
                float dz = b.Z - u.Z;
                float dl = MathF.Max(0.01f, MathF.Sqrt(dx * dx + dz * dz));
                float hitX = u.X + (dx / dl) * MathF.Min(dl * 0.55f, u.Radius + 0.55f);
                float hitZ = u.Z + (dz / dl) * MathF.Min(dl * 0.55f, u.Radius + 0.55f);
                float hitY = Map.SampleHeight(hitX, hitZ) + 0.95f;
                EmitEvent(SimEventType.BuildHammer, u.Team, hitX, hitY, hitZ, b.Id, EnumCodec.ToKey(b.Kind));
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
                        if (!IsFarmOccupiedByAnother(b.Id, u.Id))
                        {
                            u.LastGatherNodeId = b.Id;
                            u.HasTargetGatherKind = true;
                            u.TargetGatherKind = ResourceKind.Food;
                            u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = b.Id, HasTargetPos = true, TargetPos = new Vec2(b.X, b.Z) };
                            return;
                        }
                        var freeFarm = FindNearestFreeFarm(u.Team, b.X, b.Z, 12.0f, b.Id, u.Id);
                        if (freeFarm != null)
                        {
                            u.LastGatherNodeId = freeFarm.Id;
                            u.HasTargetGatherKind = true;
                            u.TargetGatherKind = ResourceKind.Food;
                            u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = freeFarm.Id, HasTargetPos = true, TargetPos = new Vec2(freeFarm.X, freeFarm.Z) };
                            AssignApproachPath(u, freeFarm.X, freeFarm.Z, 1.15f, false);
                            return;
                        }
                    }
                    else if (b.Kind == BuildingKind.LumberCamp || b.Kind == BuildingKind.MiningCamp || b.Kind == BuildingKind.Mill)
                    {
                        // Auto-assign drop-off camp builder to nearest matching resource within 16m so they don't stand falsely idle!
                        ResourceNode? autoNode = null;
                        float bestD = 16.0f;
                        for (int ri = 0; ri < Resources.Count; ri++)
                        {
                            var rn = Resources[ri];
                            if (rn.Depleted || rn.Amount <= 0.05f) continue;
                            bool matches = b.Kind == BuildingKind.LumberCamp ? rn.ResourceKind == ResourceKind.Wood
                                : b.Kind == BuildingKind.Mill ? rn.ResourceKind == ResourceKind.Food
                                : (rn.ResourceKind == ResourceKind.Gold || rn.ResourceKind == ResourceKind.Stone);
                            if (!matches) continue;
                            float rd = Hypot(rn.X - b.X, rn.Z - b.Z);
                            if (rd < bestD) { bestD = rd; autoNode = rn; }
                        }
                        if (autoNode != null)
                        {
                            AssignGatherNode(u, autoNode);
                            return;
                        }
                    }
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                }
            }
            else
            {
                bool isNeutralStorm = b.Team == TeamConstants.NeutralPeasants && b.IsStormDamaged;
                float repRate = isNeutralStorm ? 42f : 28f;
                if (isNeutralStorm) b.LastRepairerTeam = u.Team;
                b.Hp = MathF.Min(b.MaxHp, b.Hp + repRate * dt);
                if (b.Hp >= b.MaxHp)
                {
                    if (isNeutralStorm)
                    {
                        b.IsStormDamaged = false;
                        EmitEvent(SimEventType.BuildingComplete, u.Team, b.X, b.Y + 1.4f, b.Z, b.Id, EnumCodec.ToKey(b.Kind));
                        OnNeutralStormBuildingRepaired(b, u.Team);
                    }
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
            if (dist <= b.Radius + u.Radius + 2.25f || ComputeDistanceToBuildingSurface(b, u.X, u.Z) <= u.Radius + 1.65f)
            {
                u.GarrisonedInId = b.Id;
                b.GarrisonedUnitIds.Add(u.Id);
                u.Selected = false;
                u.Vx = 0f; u.Vz = 0f;
                u.Waypoints.Clear();
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                return;
            }
            if (u.Waypoints.Count == 0) AssignApproachPath(u, b.X, b.Z, b.Radius + u.Radius + 0.45f, false);
            if (!MoveAlongWaypoints(u, stats, dt) && dist > 0.1f)
            {
                float dirX = (b.X - u.X) / dist;
                float dirZ = (b.Z - u.Z) / dist;
                float spd = GetEffectiveUnitSpeed(u, stats);
                u.X = Math.Clamp(u.X + dirX * spd * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                u.Z = Math.Clamp(u.Z + dirZ * spd * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                u.Y = Map.SampleHeight(u.X, u.Z);
                u.Rotation = MathF.Atan2(dirX, dirZ);
                u.AnimState = UnitAnimState.Walk;
            }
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
            bool isCloseFoodGather = u.Order.Kind == OrderKind.Gather &&
                _resourceById.TryGetValue(u.Order.TargetId, out var gNode) &&
                (gNode.Kind == NatureKind.BerryBush || gNode.Kind == NatureKind.Deer);
            float finalArrivalDist = isCloseFoodGather
                ? 0.24f
                : ((u.HasCustomFormation && (u.Order.Kind == OrderKind.Move || u.Order.Kind == OrderKind.AttackMove)) ? 0.28f : 0.65f);
            if (u.Waypoints.Count == 1 && dist < finalArrivalDist)
            {
                u.Waypoints.RemoveAt(0);
                u.Vx = 0f; u.Vz = 0f;
                return false;
            }

            float spd = GetEffectiveUnitSpeed(u, stats);
            float dirX = dist > 1e-4f ? dx / dist : 0f;
            float dirZ = dist > 1e-4f ? dz / dist : 0f;

            if (u.BridgePassTimer > 0f)
                u.BridgePassTimer = MathF.Max(0f, u.BridgePassTimer - dt);

            int ignoreSepUnitId = (u.Order.Kind == OrderKind.AttackUnit && IsMeleeOnlyAttacker(u.Kind)) ? u.Order.TargetId : -1;
            var sep = IsUnitFlying(u) ? default : _spatial.ComputeSeparationVelocity(u, Units, 2.4f, ignoreSepUnitId);
            float sepScale = (u.Order.Kind == OrderKind.AttackUnit && IsMeleeOnlyAttacker(u.Kind)) ? 0.24f : 0.42f;
            if (!IsUnitFlying(u) && (u.BridgePassTimer > 0f || IsNearWaterBridge(u.X, u.Z)))
            {
                sepScale *= 0.42f;
                float sepAlong = sep.X * dirX + sep.Z * dirZ;
                float sepLatX = sep.X - dirX * sepAlong;
                float sepLatZ = sep.Z - dirZ * sepAlong;
                float fwdSep = MathF.Max(0f, sepAlong);
                sep = new Vec2(dirX * fwdSep + sepLatX * 0.35f, dirZ * fwdSep + sepLatZ * 0.35f);
            }
            float vx = dirX * spd + sep.X * sepScale;
            float vz = dirZ * spd + sep.Z * sepScale;

            float prevX = u.X;
            float prevZ = u.Z;
            float nx = Math.Clamp(u.X + vx * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            float nz = Math.Clamp(u.Z + vz * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            if (!float.IsFinite(nx) || !float.IsFinite(nz))
            {
                nx = u.X;
                nz = u.Z;
            }

            // Tangential perimeter slide: if candidate step enters a solid building or tree/mine perimeter,
            // deflect smoothly along the tangent around that obstacle toward the waypoint!
            if (!IsUnitFlying(u))
            {
                int skipGarrisonId = u.Order.Kind == OrderKind.Garrison ? u.Order.TargetId : -1;
                bool slid = false;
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
                    slid = true;
                    break;
                }

                if (!slid)
                {
                    int skipGatherId = u.Order.Kind == OrderKind.Gather ? u.Order.TargetId : -1;
                    _resourceSpatial.QueryRadius(nx, nz, 3.2f, Resources, _resScratch);
                    int rCount = Resources.Count;
                    for (int k = 0; k < _resScratch.Count; k++)
                    {
                        int rIdx = _resScratch[k];
                        if ((uint)rIdx >= (uint)rCount) continue;
                        var r = Resources[rIdx];
                        if (r.Depleted || r.Amount <= 0f || r.Id == skipGatherId || r.Kind == NatureKind.BerryBush || r.Kind == NatureKind.Deer) continue;

                        float resRad = IsTreeKind(r.Kind) ? MathF.Max(0.55f, r.Radius * 0.58f) : (r.Radius * 0.78f);
                        float minDist = resRad + u.Radius + 0.12f;
                        float cdx = nx - r.X;
                        float cdz = nz - r.Z;
                        if (cdx * cdx + cdz * cdz >= minDist * minDist) continue;

                        float rdx = u.X - r.X;
                        float rdz = u.Z - r.Z;
                        float rLen = Hypot(rdx, rdz);
                        float rnX = rLen > 1e-4f ? rdx / rLen : 1f;
                        float rnZ = rLen > 1e-4f ? rdz / rLen : 0f;

                        float t1X = -rnZ, t1Z = rnX;
                        float dot1 = t1X * dirX + t1Z * dirZ;
                        float tanX = dot1 >= 0f ? t1X : -t1X;
                        float tanZ = dot1 >= 0f ? t1Z : -t1Z;

                        vx = tanX * spd + rnX * (spd * 0.22f);
                        vz = tanZ * spd + rnZ * (spd * 0.22f);
                        nx = Math.Clamp(u.X + vx * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        nz = Math.Clamp(u.Z + vz * dt, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        break;
                    }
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

            // Solid building & resource push-out collision: no villager or soldier may ever clip into houses, walls, trees, or mines!
            ResolveSolidBuildingCollision(u);
            ResolveSolidResourceCollision(u);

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
                // 3-Stage Escalating Stuck Recovery (0.45s -> alternate perimeter angle; 1.05s -> walkable eject + opposite slot;
                // 1.65s -> 8s temporary target blacklist & auto-switch to nearest reachable open resource node!)
                if (!_unitProgressCheck.TryGetValue(u.Id, out var anchor))
                {
                    anchor = (u.X, u.Z, ElapsedSeconds);
                    _unitProgressCheck[u.Id] = anchor;
                }
                float netMoved = Hypot(u.X - anchor.x, u.Z - anchor.z);
                float sinceAnchor = ElapsedSeconds - anchor.time;

                if (netMoved >= 0.90f)
                {
                    _unitProgressCheck[u.Id] = (u.X, u.Z, ElapsedSeconds);
                    _unitStuckTimers[u.Id] = 0f;
                    _unitStuckCount[u.Id] = 0;
                }
                else if (actSpeed < 0.35f || (sinceAnchor >= 0.45f && netMoved < 0.38f))
                {
                    float stuck = (_unitStuckTimers.TryGetValue(u.Id, out float s0) ? s0 : 0f) + dt;
                    _unitStuckTimers[u.Id] = stuck;
                    int stage = _unitStuckCount.TryGetValue(u.Id, out int sc) ? sc : 0;

                    if (stage == 0 && stuck >= 0.45f)
                    {
                        _unitStuckCount[u.Id] = 1;
                        int altAngle = (u.Id % 2 == 0) ? 3 : -3;
                        AssignTargetApproachPath(u, true, altAngle);
                    }
                    else if (stage == 1 && stuck >= 1.05f)
                    {
                        _unitStuckCount[u.Id] = 2;
                        if (!Nav.IsWorldWalkable(u.X, u.Z))
                        {
                            var cell = Map.WorldToCell(u.X, u.Z);
                            if (Nav.TryFindNearestWalkableCell(cell.cx, cell.cz, out int wcx, out int wcz, 8))
                            {
                                var w = Map.CellToWorld(wcx, wcz);
                                if (IsSpotClearOfSolidBuildings(w.X, w.Z, u.Radius + 0.15f))
                                {
                                    u.X = Math.Clamp(w.X, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                                    u.Z = Math.Clamp(w.Z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                                }
                            }
                        }
                        AssignTargetApproachPath(u, true, 8); // opposite side perimeter slot
                    }
                    else if (stage >= 2 && stuck >= 1.65f)
                    {
                        _unitStuckTimers[u.Id] = 0f;
                        _unitStuckCount[u.Id] = 0;
                        _unitProgressCheck[u.Id] = (u.X, u.Z, ElapsedSeconds);

                        if (u.Order.Kind == OrderKind.Gather)
                        {
                            // Blacklist congested/unreachable target node for 8 seconds and switch to nearest reachable open node!
                            _unitBlockedNodes[(u.Id, u.Order.TargetId)] = ElapsedSeconds + 8.0f;
                            var desiredKind = u.HasTargetGatherKind ? u.TargetGatherKind : ResourceKind.Wood;
                            var altNode = FindNearestResourceNodeForUnit(u, desiredKind, false);
                            if (altNode != null)
                            {
                                AssignGatherNode(u, altNode);
                                return true;
                            }
                        }
                        else if (u.Order.Kind == OrderKind.ReturnResource)
                        {
                            var drop = FindNearestDropoff(u.Team, u.CarryKind, u.X, u.Z);
                            if (drop != null)
                                AssignApproachPath(u, drop.X, drop.Z, drop.Radius + u.Radius + 0.85f, true, 5);
                        }
                        else if ((u.Order.Kind == OrderKind.Move || u.Order.Kind == OrderKind.AttackMove) && u.Order.HasTargetPos &&
                                 Hypot(u.X - u.Order.TargetPos.X, u.Z - u.Order.TargetPos.Z) <= 2.2f)
                        {
                            u.Waypoints.Clear();
                            u.Vx = 0f;
                            u.Vz = 0f;
                            return false;
                        }
                        else
                        {
                            AssignTargetApproachPath(u, true, 4);
                        }
                    }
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
                    u.AnimState = (isCombatOrder || stats.MoveSpeed >= 4.7f) ? UnitAnimState.Run : UnitAnimState.Walk;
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
            if (p.Alignment >= 100f) rate *= 1.10f; // Kitsune +100 Peaceful Harmony gather boost
            if (!_humanTeams.Contains(team) && TeamConstants.IsPlayableTeam(team))
                rate *= StrategicAi.GetDifficultyEcoMultiplier(Config.Difficulty);
            return rate;
        }

        private float GetEffectiveUnitSpeed(UnitEntity u, UnitStats stats, bool ignoreFormationCap = false)
        {
            var p = Players[u.Team];
            var mods = GameData.GetCiv(p.Civ).Modifiers;
            float spd = stats.MoveSpeed;

            if (stats.HasClass(ArmorClass.Cavalry)) spd *= mods.CavalrySpeedMultiplier;
            if (stats.HasClass(ArmorClass.Infantry)) spd *= mods.InfantrySpeedMultiplier;
            if (u.CommanderAuraTimer > 0f || u.IsSquadCommander) spd *= 1.10f;
            if (IsDemonUnit(u) && p.Alignment <= -300f) spd *= 1.12f; // Oni -300 Demon Swiftness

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
            if (u.TanzenSpinTimer > 0f) spd *= 1.18f;
            if (u.TanzenDemonBloodTimer > 0f) spd *= 1.22f;
            if (u.Kind == UnitKind.HeroYukihime && u.FrostShieldTimer > 0f) spd *= 1.25f;
            if (u.SlowTimer > 0f) spd *= 0.55f;
            if (u.Kind == UnitKind.DemonJorogumo && u.JorogumoMutated) spd *= 1.12f;
            if (!ignoreFormationCap && u.FormationMoveSpeedCap > 0f &&
                (u.Order.Kind == OrderKind.Move || u.Order.Kind == OrderKind.AttackMove))
                spd = MathF.Min(spd, u.FormationMoveSpeedCap);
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
            if (u.TanzenDemonBloodTimer > 0f) rate /= 1.25f;
            return MathF.Max(0.25f, rate);
        }

        private static void ApplyCommitAttackCooldown(UnitEntity u, UnitStats stats)
        {
            float rate = ComputeEffectiveAttackRate(u, stats);
            float postWindup = rate * (1f - Math.Clamp(stats.HitTiming, 0.10f, 0.70f));
            u.AttackCooldown = MathF.Max(0.18f, postWindup);
            u.AttackReleaseTimer = 0.36f;
        }

        private void StartAttackWindup(UnitEntity u, UnitStats stats, int targetId, PendingTargetType tType)
        {
            float rate = ComputeEffectiveAttackRate(u, stats);
            // SC2 Stutter-Step: only apply a tiny 0.12s windup-cancel guard here so kiting mid-windup
            // does NOT burn the entire attack cooldown; full post-hit cooldown applies on commit in ResolvePendingAttack!
            u.AttackCooldown = MathF.Max(u.AttackCooldown, 0.12f);
            float dur = MathF.Max(0.08f, rate * stats.HitTiming);
            u.PendingAttackTimer = dur;
            u.PendingAttackDuration = dur;
            u.PendingAttackTargetId = targetId;
            u.PendingAttackTargetType = tType;
            u.AttackSeq++;
            u.AnimState = (u.AttackSeq % 2 == 0) ? UnitAnimState.Attack2 : UnitAnimState.Attack;
            u.AnimTime = 0f;
        }

        private static void CancelPendingAttack(UnitEntity u)
        {
            u.PendingAttackTimer = 0f;
            u.PendingAttackDuration = 0f;
            u.PendingAttackTargetId = -1;
            u.PendingAttackTargetType = PendingTargetType.None;
            u.PendingBombThrow = false;
        }

        private void ResolvePendingAttack(UnitEntity u)
        {
            int targetId = u.PendingAttackTargetId;
            var targetType = u.PendingAttackTargetType;
            bool isBombThrow = u.PendingBombThrow;
            CancelPendingAttack(u);
            if (u.Hp <= 0f || u.GarrisonedInId >= 0) return;
            if (SunmoPeaceTimer > 0f && targetType != PendingTargetType.Animal) return;

            if (isBombThrow)
            {
                float tx, ty, tz;
                if (targetType == PendingTargetType.Unit &&
                    _unitById.TryGetValue(targetId, out var bombTargetU) &&
                    bombTargetU.Hp > 0f && bombTargetU.GarrisonedInId < 0)
                {
                    tx = bombTargetU.X;
                    ty = bombTargetU.Y;
                    tz = bombTargetU.Z;
                }
                else if (targetType == PendingTargetType.Building &&
                         _buildingById.TryGetValue(targetId, out var bombTargetB) &&
                         bombTargetB.Hp > 0f)
                {
                    tx = bombTargetB.X;
                    ty = bombTargetB.Y;
                    tz = bombTargetB.Z;
                }
                else
                {
                    return;
                }

                u.Rotation = MathF.Atan2(tx - u.X, tz - u.Z);
                float fX = MathF.Sin(u.Rotation);
                float fZ = MathF.Cos(u.Rotation);
                float sx = u.X + fX * 0.35f;
                float sy = u.Y + 2.05f;
                float sz = u.Z + fZ * 0.35f;
                SpawnProjectile(
                    ProjectileKind.FireBomb,
                    u.Team,
                    24f,
                    DamageType.Gunpowder,
                    bonusVsBldg: 28f,
                    splashRadius: 2.95f,
                    startPos: new Vec3(sx, sy, sz),
                    targetPos: new Vec3(tx, ty + 0.55f, tz),
                    targetId: targetId,
                    targetType: targetType,
                    speed: 16.5f,
                    arcHeight: 3.1f,
                    isFlaming: true,
                    effectBurn: 5.0f,
                    sourceUnitId: u.Id);
                u.AttackCooldown = 0.48f;
                u.AttackReleaseTimer = 0.34f;
                EmitEvent(SimEventType.FireArrowFired, u.Team, sx, sy, sz, u.Id, "fire_bomb_throw");
                return;
            }

            // Shinobi / Iga Jonin shadow stealth MUST break on ANY attack target (Unit, Neutral, Yokai/Animal, Building)!
            bool wasStealthAmbush = false;
            if (u.StealthTimer > 0f)
            {
                wasStealthAmbush = true;
                u.StealthTimer = 0f;
                EmitEvent(SimEventType.IaidoCrit, u.Team, u.X, u.Y + 1.1f, u.Z, u.Id, "ambush");
            }

            var stats = GameData.GetUnit(u.Kind);
            if (targetType == PendingTargetType.Animal)
            {
                if (_animalById.TryGetValue(targetId, out var animal) && !animal.Dead)
                {
                    ApplyCommitAttackCooldown(u, stats);
                    if (u.Kind == UnitKind.Villager && animal.Kind == NatureKind.Deer)
                    {
                        u.GatherTool = VillagerTool.Spear;
                        SpawnProjectile(
                            ProjectileKind.HuntingSpear,
                            u.Team,
                            28f,
                            DamageType.Pierce,
                            0f,
                            0f,
                            new Vec3(u.X, u.Y + 1.35f, u.Z),
                            new Vec3(animal.X, animal.Y + 0.75f, animal.Z),
                            animal.Id,
                            PendingTargetType.Animal,
                            21f,
                            0.85f,
                            isFlaming: false,
                            sourceUnitId: u.Id);
                        EmitEvent(SimEventType.ArrowFired, u.Team, u.X, u.Y + 1.35f, u.Z, u.Id, "hunting_spear");
                    }
                    else if (stats.ProjectileKind != ProjectileKind.None)
                    {
                        var outA = ComputeUnitAttackOutput(u, null);
                        bool isFlaming = IsOdaFlamingYumi(u) || u.IsDemonCopy;
                        float pDmg = isFlaming ? outA.damage + 2f : outA.damage;
                        if (animal.IsMythic)
                        {
                            pDmg += stats.BonusVs[(int)BonusTarget.Demon];
                            if (stats.HasClass(ArmorClass.Monk)) pDmg = MathF.Round(pDmg * 1.45f);
                        }
                        if (wasStealthAmbush) pDmg = MathF.Round(pDmg * 1.65f);
                        SpawnProjectile(
                            stats.ProjectileKind,
                            u.Team,
                            pDmg,
                            stats.DamageType,
                            0f,
                            stats.SplashRadius,
                            new Vec3(u.X, u.Y + 1.4f, u.Z),
                            new Vec3(animal.X, animal.Y + 0.75f, animal.Z),
                            animal.Id,
                            PendingTargetType.Animal,
                            stats.ProjectileSpeed > 0f ? stats.ProjectileSpeed : 24f,
                            GetProjectileArcHeight(stats.ProjectileKind),
                            isFlaming,
                            sourceUnitId: u.Id);
                        EmitEvent(isFlaming ? SimEventType.FireArrowFired : GetFireEventType(stats.ProjectileKind), u.Team, u.X, u.Y + 1.4f, u.Z, u.Id);
                    }
                    else
                    {
                        var outA = ComputeUnitAttackOutput(u, null);
                        float aDmg = outA.damage;
                        if (animal.IsMythic)
                        {
                            aDmg += stats.BonusVs[(int)BonusTarget.Demon];
                            if (stats.HasClass(ArmorClass.Monk)) aDmg = MathF.Round(aDmg * 1.45f);
                        }
                        if (wasStealthAmbush) aDmg = MathF.Round(aDmg * 1.65f);
                        ApplyDamageToAnimal(animal, aDmg, u);
                        EmitEvent(SimEventType.MeleeHit, u.Team, animal.X, animal.Y + 0.7f, animal.Z, u.Id, EnumCodec.ToKey(u.Kind));
                    }
                }
                return;
            }

            if (targetType == PendingTargetType.Building)
            {
                if (!_buildingById.TryGetValue(targetId, out var bldg) || bldg.Hp <= 0f) return;
                ApplyCommitAttackCooldown(u, stats);
                var outB = ComputeUnitAttackOutput(u, null);
                float dmg = outB.damage + outB.bonusVsBuilding;
                if (wasStealthAmbush) dmg = MathF.Round(dmg * 1.65f);
                if (stats.ProjectileKind != ProjectileKind.None)
                {
                    bool isFlaming = IsOdaFlamingYumi(u) || u.IsDemonCopy;
                    SpawnProjectile(stats.ProjectileKind, u.Team, dmg, stats.DamageType, 0f, stats.SplashRadius,
                        new Vec3(u.X, u.Y + 1.4f, u.Z), new Vec3(bldg.X, bldg.Y + 1.2f, bldg.Z),
                        bldg.Id, PendingTargetType.Building, stats.ProjectileSpeed > 0f ? stats.ProjectileSpeed : 24f,
                        GetProjectileArcHeight(stats.ProjectileKind),
                        isFlaming,
                        effectBurn: isFlaming ? 2.5f : 0f,
                        sourceUnitId: u.Id);
                    EmitEvent(isFlaming ? SimEventType.FireArrowFired : GetFireEventType(stats.ProjectileKind), u.Team, u.X, u.Y + 1.4f, u.Z, u.Id);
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
                if (Hypot(target.X - u.X, target.Z - u.Z) > hitRange + 1.35f)
                    return;
            }

            ApplyCommitAttackCooldown(u, stats);
            var outU = ComputeUnitAttackOutput(u, target);
            float damage = wasStealthAmbush ? MathF.Round(outU.damage * 1.65f) : outU.damage;

            if (stats.ProjectileKind != ProjectileKind.None)
            {
                int burst = Math.Max(1, stats.BurstCount);
                bool isFlaming = IsOdaFlamingYumi(u) || u.IsDemonCopy;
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
                        effectBurn: u.Kind == UnitKind.IgaJonin ? 2.6f : (u.Kind == UnitKind.KansaiDragon ? 4.0f : (isFlaming ? 2.5f : 0f)),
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
                    if (u.IsDemonCopy) IgniteUnit(target, 4.0f, 8f, u.Team, u.Id);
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
                    if (isAka) { target.StunTimer = MathF.Max(target.StunTimer, 1.05f); IgniteUnit(target, 4.0f, 8f, u.Team, u.Id); }
                    else if (u.IsDemonCopy) { IgniteUnit(target, 4.0f, 8f, u.Team, u.Id); }

                    float splashDmg = MathF.Max(1f, MathF.Round(chargeDmg * (isAka ? 0.45f : 0.35f)));
                    _spatial.QueryRadius(target.X, target.Z, splashRad, Units, _cleaveScratch);
                    CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                    for (int k = 0; k < _cleaveTargets.Count; k++)
                    {
                        var o = _cleaveTargets[k];
                        if (o.Id == target.Id || o.Hp <= 0f || !AreTeamsHostile(u.Team, o.Team) || IsAirborneUnit(o)) continue;
                        ApplyDamageToUnit(o, splashDmg, stats.DamageType, u.Team, 0.24f, false, u.Id);
                        ApplyKnockback(o, u.X, u.Z, isAka ? 5.6f : 4.5f);
                        if (isAka) { o.StunTimer = MathF.Max(o.StunTimer, 0.85f); IgniteUnit(o, 4.0f, 8f, u.Team, u.Id); }
                        else if (u.IsDemonCopy) { IgniteUnit(o, 4.0f, 8f, u.Team, u.Id); }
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
                IgniteUnit(target, 4.0f, 8f, u.Team, u.Id);
                ApplyKnockback(target, u.X, u.Z, isSlam ? 6.8f : 3.2f);

                _spatial.QueryRadius(target.X, target.Z, cleaveRad, Units, _cleaveScratch);
                CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                for (int k = 0; k < _cleaveTargets.Count; k++)
                {
                    var o = _cleaveTargets[k];
                    if (o.Id == target.Id || o.Hp <= 0f || !AreTeamsHostile(u.Team, o.Team) || IsAirborneUnit(o)) continue;
                    ApplyDamageToUnit(o, MathF.Round(mainDmg * 0.48f), stats.DamageType, u.Team, 0.24f, false, u.Id);
                    IgniteUnit(o, 4.0f, 8f, u.Team, u.Id);
                    if (isSlam) ApplyKnockback(o, u.X, u.Z, 4.8f);
                }
                EmitEvent(isSlam ? SimEventType.YokaiOniSlam : SimEventType.IaidoCrit, u.Team, target.X, target.Y + 1f, target.Z, u.Id, isSlam ? "quake" : "onijutsu");
                return;
            }

            // Tanzen Water-Breathing sweeping katana cleave + 30% passive Demon decapitation!
            if (u.Kind == UnitKind.HeroTanzen)
            {
                u.ComboCount++;
                ApplyDamageToUnit(target, damage, stats.DamageType, u.Team, 0.28f, false, u.Id);
                ApplyKnockback(target, u.X, u.Z, 2.8f);
                TryTanzenDecapitateDemon(u, target, guaranteed: false);

                _spatial.QueryRadius(target.X, target.Z, 2.35f, Units, _cleaveScratch);
                CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                for (int k = 0; k < _cleaveTargets.Count; k++)
                {
                    var o = _cleaveTargets[k];
                    if (o.Id == target.Id || o.Hp <= 0f || !AreTeamsHostile(u.Team, o.Team) || IsAirborneUnit(o)) continue;
                    float arcDmg = MathF.Round(ComputeUnitAttackOutput(u, o).damage * 0.52f);
                    ApplyDamageToUnit(o, arcDmg, stats.DamageType, u.Team, 0.22f, false, u.Id);
                    ApplyKnockback(o, u.X, u.Z, 2.2f);
                }
                EmitEvent(SimEventType.HeroTanzenWaterSlash, u.Team, target.X, target.Y + 1.0f, target.Z, u.Id, u.TanzenDemonBloodTimer > 0f ? $"blood|{target.Id}" : target.Id.ToString());
                return;
            }

            // Yukihime Frost Naginata sweeping cleave + Permafrost chill
            if (u.Kind == UnitKind.HeroYukihime)
            {
                u.ComboCount++;
                ApplyDamageToUnit(target, damage, stats.DamageType, u.Team, 0.28f, false, u.Id);
                if (target.Hp > 0f && target.InvulnerableTimer <= 0f)
                    target.SlowTimer = MathF.Max(target.SlowTimer, 3.0f);

                _spatial.QueryRadius(target.X, target.Z, 2.4f, Units, _cleaveScratch);
                CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                for (int k = 0; k < _cleaveTargets.Count; k++)
                {
                    var o = _cleaveTargets[k];
                    if (o.Id == target.Id || o.Hp <= 0f || !AreTeamsHostile(u.Team, o.Team) || IsAirborneUnit(o)) continue;
                    float arcDmg = MathF.Round(ComputeUnitAttackOutput(u, o).damage * 0.35f);
                    ApplyDamageToUnit(o, arcDmg, stats.DamageType, u.Team, 0.20f, false, u.Id);
                    if (o.Hp > 0f && o.InvulnerableTimer <= 0f)
                        o.SlowTimer = MathF.Max(o.SlowTimer, 3.0f);
                }
                EmitEvent(SimEventType.HeroYukihimeSlash, u.Team, target.X, target.Y + 1.0f, target.Z, u.Id, target.Id.ToString());
                return;
            }

            // Samurai / Hatamoto 3rd-hit Iaido Crit + 2-target cleave
            if (u.Kind == UnitKind.Samurai || u.Kind == UnitKind.TokugawaHatamoto)
            {
                u.ComboCount++;
                if (u.ComboCount % 3 == 0)
                {
                    ApplyDamageToUnit(target, MathF.Round(damage * 1.75f), stats.DamageType, u.Team, 0.32f, false, u.Id);
                    if (u.IsDemonCopy) IgniteUnit(target, 4.0f, 8f, u.Team, u.Id);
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
                        if (u.IsDemonCopy) IgniteUnit(o, 4.0f, 8f, u.Team, u.Id);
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
                if (totalDealt > 0f) u.Hp = MathF.Min(u.MaxHp, u.Hp + MathF.Round(totalDealt * 0.35f));
                EmitEvent(SimEventType.DemonSuuibaBloodNova, u.Team, target.X, target.Y + 0.9f, target.Z, u.Id);
                return;
            }

            // Standard melee hit
            ApplyDamageToUnit(target, damage, stats.DamageType, u.Team, 0.22f, false, u.Id);
            if (u.IsDemonCopy) IgniteUnit(target, 4.0f, 8f, u.Team, u.Id);
            EmitEvent(SimEventType.MeleeHit, u.Team, target.X, target.Y + 0.9f, target.Z, u.Id, EnumCodec.ToKey(u.Kind));
        }

        private bool IsOdaFlamingYumi(UnitEntity u) =>
            u.Kind == UnitKind.Yumi && TeamConstants.IsPlayableTeam(u.Team) && Players[u.Team].Civ == CivId.Oda;

        private bool IsDemonUnit(UnitEntity u) => GameData.GetUnit(u.Kind).HasClass(ArmorClass.Demon) || u.IsDemonCopy;

        private static bool IsRegularDemonUnit(UnitEntity u) =>
            !u.IsDemonCopy && (
                u.Kind == UnitKind.DemonAkuryo ||
                u.Kind == UnitKind.DemonJorogumo ||
                u.Kind == UnitKind.DemonOndeko ||
                u.Kind == UnitKind.DemonSuuiba);

        private void StartDemonCorpseFeast(UnitEntity demon, UnitEntity corpse)
        {
            corpse.CorpseConsumed = true;
            demon.Rotation = MathF.Atan2(corpse.X - demon.X, corpse.Z - demon.Z);
            demon.DemonFeastTimer = 1.25f;
            demon.FeastVictimId = corpse.Id;
            demon.FeastProgress = 0.0f;
            demon.FeastHealed = false;
            CancelPendingAttack(demon);
            demon.Vx = 0f;
            demon.Vz = 0f;
            demon.AnimState = UnitAnimState.Eat;
            demon.AnimTime = 0f;
            if (demon.Kind == UnitKind.DemonJorogumo)
            {
                demon.JorogumoMutated = true;
                demon.JorogumoCombatCooldown = 7.0f;
            }
        }

        private bool TryScavengeNearbyCorpse(UnitEntity demon)
        {
            UnitEntity? bestCorpse = null;
            float bestDistSq = 5.5f * 5.5f;
            int uCount = Units.Count;
            for (int i = 0; i < uCount; i++)
            {
                var c = Units[i];
                if (c.Hp > 0f || c.CorpseConsumed || c.DevouredByHeroId >= 0 || c.DeathTimer >= 2.2f) continue;
                if (IsDemonUnit(c) || !AreTeamsHostile(demon.Team, c.Team)) continue;
                float dx = c.X - demon.X;
                if (MathF.Abs(dx) > 5.5f) continue;
                float dz = c.Z - demon.Z;
                if (MathF.Abs(dz) > 5.5f) continue;
                float dSq = dx * dx + dz * dz;
                if (dSq <= bestDistSq)
                {
                    bestDistSq = dSq;
                    bestCorpse = c;
                }
            }
            if (bestCorpse == null) return false;
            StartDemonCorpseFeast(demon, bestCorpse);
            return true;
        }

        private bool HasDaimyoAura(UnitEntity unit)
        {
            // Only General Daimyo (Commander Daimyo) grants the +20% Bushido Aura; regular Daimyo has NO passive aura
            _spatial.QueryRadius(unit.X, unit.Z, 12.0f, Units, _daimyoAuraScratch);
            int unitCount = Units.Count;
            for (int k = 0; k < _daimyoAuraScratch.Count; k++)
            {
                int idx = _daimyoAuraScratch[k];
                if ((uint)idx >= (uint)unitCount) continue;
                var a = Units[idx];
                if (a.Team == unit.Team && a.Kind == UnitKind.Daimyo && a.IsSquadCommander && a.Hp > 0f && a.GarrisonedInId < 0)
                    return true;
            }
            return false;
        }

        internal (float damage, float bonusVsBuilding) ComputeUnitAttackOutput(UnitEntity attacker, UnitEntity? target)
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
            else if (attacker.IsSquadCommander || attacker.CommanderAuraTimer > 0f) atk = MathF.Round(atk * 1.15f);
            if (attacker.SolarBuffTimer > 0f) atk = MathF.Round(atk * 1.4f);
            if (attacker.TanzenDemonBloodTimer > 0f) atk = MathF.Round(atk * 1.55f);

            bool isDemon = IsDemonUnit(attacker);
            if (!isDemon && player.Alignment >= 400f) atk = MathF.Round(atk * 1.18f);
            else if (isDemon)
            {
                float oniScore = MathF.Max(0f, -player.Alignment);
                if (oniScore >= 400f) atk = MathF.Round(atk * 1.22f);
                else if (oniScore >= 200f) atk = MathF.Round(atk * 1.10f);
            }
            if (player.Alignment <= -100f) bonusVsBuilding += MathF.Round(atk * 0.10f);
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
            if (target != null && IsDemonUnit(target))
            {
                if (stats.HasClass(ArmorClass.Monk))
                    totalDmg = MathF.Round(totalDmg * 1.45f);
                else if (!isDemon && player.Alignment >= 500f)
                    totalDmg = MathF.Round(totalDmg * 1.35f);
                else if (!isDemon && player.Alignment >= 300f)
                    totalDmg = MathF.Round(totalDmg * 1.20f);
            }
            return (totalDmg, bonusVsBuilding);
        }

        private static void IgniteUnit(UnitEntity target, float duration = 4.0f, float dps = 8f, int sourceTeam = -1, int sourceUnitId = -1)
        {
            if (target.Hp <= 0f || target.FireImmune || target.IsDemonCopy || target.InvulnerableTimer > 0f) return;
            target.BurnTimer = MathF.Max(target.BurnTimer, duration);
            target.BurnDps = MathF.Max(target.BurnDps, dps);
            if (sourceTeam >= 0) target.BurnSourceTeam = sourceTeam;
            if (sourceUnitId >= 0) target.BurnSourceUnitId = sourceUnitId;
            if (target.BurnTickTimer <= 0f) target.BurnTickTimer = 0.5f;
        }

        private void TriggerPeasantBuildingAlarm(BuildingEntity anchorBldg, int attackerTeam)
        {
            if (!TeamConstants.IsPlayableTeam(attackerTeam) || anchorBldg.Hp <= 0f) return;
            int teamBit = 1 << attackerTeam;
            bool firstAlert = (anchorBldg.HostileToTeamsMask & teamBit) == 0;
            anchorBldg.HostileToTeamsMask |= teamBit;

            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Hp <= 0f || !b.IsConstructed || b.Team != TeamConstants.NeutralPeasants || b.Kind == BuildingKind.Farm) continue;
                if (Hypot(b.X - anchorBldg.X, b.Z - anchorBldg.Z) <= 22.0f)
                    b.HostileToTeamsMask |= teamBit;
            }

            // All surviving untied peaceful villagers within 26m panic and sprint inside the home building!
            for (int i = 0; i < Units.Count; i++)
            {
                var p = Units[i];
                if (p.Hp <= 0f || p.GarrisonedInId >= 0 || p.Kind != UnitKind.PeacefulPeasant || p.Team != TeamConstants.NeutralPeasants) continue;
                if (p.IsCaptiveTied) continue;
                if (Hypot(p.X - anchorBldg.X, p.Z - anchorBldg.Z) <= 26.0f)
                {
                    p.FleeToBuildingId = anchorBldg.Id;
                    p.FleeTimer = MathF.Max(p.FleeTimer, 8.0f);
                    p.GatherTool = VillagerTool.None;
                    p.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = new Vec2(anchorBldg.X, anchorBldg.Z), TargetId = anchorBldg.Id };
                    AssignUnitPath(p, anchorBldg.X, anchorBldg.Z, false);
                }
            }

            if (firstAlert)
            {
                EmitEvent(SimEventType.ToastNotice, attackerTeam, anchorBldg.X, anchorBldg.Y + 1.8f, anchorBldg.Z, anchorBldg.Id,
                    "Жители хутора укрылись в здании и отстреливаются!");
            }
        }

        private void TriggerPeasantVillageAlarm(UnitEntity victimPeasant, int attackerTeam)
        {
            if (!TeamConstants.IsPlayableTeam(attackerTeam)) return;
            BuildingEntity? homeBldg = null;
            if (victimPeasant.HomeEnterpriseId > 0 &&
                _enterpriseById.TryGetValue(victimPeasant.HomeEnterpriseId, out var homeEnt) &&
                _buildingById.TryGetValue(homeEnt.MainBuildingId, out var entMain) &&
                entMain.Hp > 0f && entMain.IsConstructed && entMain.Team == TeamConstants.NeutralPeasants &&
                entMain.Kind != BuildingKind.Farm)
            {
                homeBldg = entMain;
            }
            if (homeBldg == null)
            {
                float bestD = 28.0f;
                for (int i = 0; i < Buildings.Count; i++)
                {
                    var b = Buildings[i];
                    if (b.Hp <= 0f || !b.IsConstructed || b.Team != TeamConstants.NeutralPeasants || b.Kind == BuildingKind.Farm) continue;
                    float d = Hypot(b.X - victimPeasant.X, b.Z - victimPeasant.Z);
                    if (d < bestD) { bestD = d; homeBldg = b; }
                }
            }
            if (homeBldg != null)
                TriggerPeasantBuildingAlarm(homeBldg, attackerTeam);
            else if (victimPeasant.Hp > 0f)
                TriggerPeasantFlee(victimPeasant, attackerTeam);
        }

        private bool IsAlreadyFightingCloseFoe(UnitEntity u)
        {
            if (u.Order.Kind != OrderKind.AttackUnit || u.Order.TargetId < 0) return false;
            if (!_unitById.TryGetValue(u.Order.TargetId, out var cur) || cur.Hp <= 0f || cur.GarrisonedInId >= 0) return false;
            return Hypot(cur.X - u.X, cur.Z - u.Z) <= 4.5f;
        }

        private void ApplyDamageToUnit(UnitEntity target, float rawDamage, DamageType damageType, int attackerTeam, float flashDuration = 0.22f, bool isFire = false, int killerUnitId = -1)
        {
            if (target.Hp <= 0f || !IsValidTeam(target.Team)) return;
            if (target.Team == TeamConstants.NeutralEdoia || target.Team == TeamConstants.NeutralQuest || SunmoPeaceTimer > 0f) return;
            if (target.InvulnerableTimer > 0f || target.DevouredByHeroId >= 0 || target.EmergeTimer > 0f || target.AwakenDelay > 0f) return;
            if (isFire && (target.FireImmune || target.IsDemonCopy)) return;

            // Defense-in-depth: force attacker stealth reveal before damage/retaliation checks
            if (killerUnitId >= 0 && _unitById.TryGetValue(killerUnitId, out var killerUnit) && killerUnit.StealthTimer > 0f)
                killerUnit.StealthTimer = 0f;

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
            if (targetPlayer.Alignment >= 200f && !IsDemonUnit(target))
            {
                meleeArmor += 1f;
                pierceArmor += 1f;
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
            if (target.IsSquadCommander || target.CommanderAuraTimer > 0f) { meleeArmor += 1f; pierceArmor += 1f; }
            float armor = damageType switch
            {
                DamageType.Melee => meleeArmor + heroArmorBonus,
                DamageType.Pierce => pierceArmor + heroArmorBonus,
                DamageType.Gunpowder => MathF.Floor((pierceArmor + heroArmorBonus) * 0.5f),
                _ => 0f,
            };

            float finalDmg = MathF.Max(1f, MathF.Round((rawDamage - armor) * hatamotoMit));
            if (target.FrostBrittleTimer > 0f) finalDmg = MathF.Max(1f, MathF.Round(finalDmg * 1.35f));
            if (target.FrostShieldTimer > 0f) finalDmg = MathF.Max(1f, MathF.Round(finalDmg * 0.65f));
            target.Hp = MathF.Max(0f, target.Hp - finalDmg);
            target.HitFlashTimer = MathF.Max(target.HitFlashTimer, flashDuration);
            if (target.Hp > 0f && attackerTeam != target.Team && target.Team != TeamConstants.NeutralPeasants)
                target.HurtTimer = MathF.Max(target.HurtTimer, 3.5f);

            MaybeEmitUnderAttack(target.Team, target.X, target.Y, target.Z, target.Id);
            NotifyDiplomacyPartnerHit(attackerTeam, target.Team, target.Hp <= 0f);

            if (target.Hp <= 0f)
            {
                if (target.Kind == UnitKind.RamBombCart)
                {
                    if (target.AnimState != UnitAnimState.Death)
                        DetonateRamBombCart(target, fromDeath: true, killerTeam: attackerTeam, killerUnitId: killerUnitId);
                    return;
                }
                HandleUnitDeath(target, attackerTeam, killerUnitId);
                return;
            }

            // Peaceful villagers flee into their home building & open light self-defense when struck by a playable team
            if (target.Kind == UnitKind.PeacefulPeasant && attackerTeam != target.Team)
            {
                if (!target.IsCaptiveTied)
                {
                    // Brief hit-stagger on the struck villager so an explicit attacker can finish the kill
                    // while unharmed village neighbors safely sprint inside the building!
                    target.SlowTimer = MathF.Max(target.SlowTimer, 2.4f);
                    if (TeamConstants.IsPlayableTeam(attackerTeam))
                        TriggerPeasantVillageAlarm(target, attackerTeam);
                    else
                        TriggerPeasantFlee(target, attackerTeam);
                }
                return;
            }

            // Smart Villager Self-Preservation: playable villagers flee immediately when struck by hostile forces/predators!
            if (target.Kind == UnitKind.Villager && TeamConstants.IsPlayableTeam(target.Team) &&
                attackerTeam != target.Team && !AreTeamsAllied(attackerTeam, target.Team) && SunmoPeaceTimer <= 0f)
            {
                if (target.ManualOrderGraceTimer <= 0f)
                {
                    float thX = target.X - MathF.Sin(target.Rotation) * 4f;
                    float thZ = target.Z - MathF.Cos(target.Rotation) * 4f;
                    if (killerUnitId >= 0 && _unitById.TryGetValue(killerUnitId, out var kU) && kU.Hp > 0f)
                    {
                        thX = kU.X;
                        thZ = kU.Z;
                    }
                    else if (HasVillagerThreatNearby(target, 16.0f, out float nearX, out float nearZ))
                    {
                        thX = nearX;
                        thZ = nearZ;
                    }
                    TriggerVillagerSelfPreservation(target, thX, thZ);
                }
                return;
            }

            // Deep Combat Retaliation & Pack Alert:
            // Any armed non-civilian unit (NeutralShumon bandits/raiders OR playable military) struck by a hostile team
            // retaliates against the attacker (even at archer/fireball range!), alerts packmates/allies, and extends leash!
            if (stats.Attack > 0f &&
                target.Kind != UnitKind.Villager &&
                target.Kind != UnitKind.PeacefulPeasant &&
                target.Kind != UnitKind.EdoiaVillager &&
                target.Kind != UnitKind.QuestWife &&
                !target.IsCaptiveTied &&
                SunmoPeaceTimer <= 0f &&
                attackerTeam >= 0 &&
                AreTeamsHostile(target.Team, attackerTeam))
            {
                bool targetMeleeOnly = IsMeleeOnlyAttacker(target.Kind);
                UnitEntity? attacker = null;
                if (killerUnitId >= 0 && _unitById.TryGetValue(killerUnitId, out var kCand) &&
                    kCand.Hp > 0f && kCand.GarrisonedInId < 0 && kCand.StealthTimer <= 0f && !IsTrojanDisguised(kCand) &&
                    AreTeamsHostile(target.Team, kCand.Team) &&
                    (!IsAirborneUnit(kCand) || !targetMeleeOnly))
                {
                    attacker = kCand;
                }
                else
                {
                    float scanRange = MathF.Max(22.0f, GetEffectiveUnitRange(target) + 8.0f);
                    _spatial.QueryRadius(target.X, target.Z, scanRange, Units, _retaliateScratch);
                    float bestDist = scanRange;
                    int uCount = Units.Count;
                    for (int k = 0; k < _retaliateScratch.Count; k++)
                    {
                        int idx = _retaliateScratch[k];
                        if ((uint)idx >= (uint)uCount) continue;
                        var cand = Units[idx];
                        if (cand.Hp <= 0f || cand.GarrisonedInId >= 0 || cand.StealthTimer > 0f || IsTrojanDisguised(cand)) continue;
                        if (cand.Team != attackerTeam || !AreTeamsHostile(target.Team, cand.Team)) continue;
                        if (IsAirborneUnit(cand) && targetMeleeOnly) continue;
                        float d = Hypot(cand.X - target.X, cand.Z - target.Z);
                        if (d <= bestDist) { bestDist = d; attacker = cand; }
                    }
                }

                if (target.Team == TeamConstants.NeutralShumon)
                {
                    if (attacker != null)
                    {
                        target.ProvokedTimer = MathF.Max(target.ProvokedTimer, 8.0f);
                        if (target.Order.Kind == OrderKind.Idle || target.Order.Kind == OrderKind.Move || !IsAlreadyFightingCloseFoe(target))
                        {
                            if (!target.HasGuardPos)
                            {
                                target.GuardPos = new Vec2(target.X, target.Z);
                                target.HasGuardPos = true;
                            }
                            target.IsAutoAcquireOrder = true;
                            target.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = attacker.Id, HasTargetPos = true, TargetPos = new Vec2(attacker.X, attacker.Z) };
                            AssignUnitPath(target, attacker.X, attacker.Z, true);
                        }

                        // Pack Alert: nearby NeutralShumon campmates within 13.5m immediately charge the attacker!
                        _spatial.QueryRadius(target.X, target.Z, 13.5f, Units, _retaliateScratch);
                        int uCount = Units.Count;
                        for (int k = 0; k < _retaliateScratch.Count; k++)
                        {
                            int idx = _retaliateScratch[k];
                            if ((uint)idx >= (uint)uCount) continue;
                            var mate = Units[idx];
                            if (mate.Id == target.Id || mate.Hp <= 0f || mate.GarrisonedInId >= 0 || mate.Team != TeamConstants.NeutralShumon || mate.IsCaptiveTied) continue;
                            if (GameData.GetUnit(mate.Kind).Attack <= 0f) continue;
                            if (IsAirborneUnit(attacker) && IsMeleeOnlyAttacker(mate.Kind)) continue;
                            mate.ProvokedTimer = MathF.Max(mate.ProvokedTimer, 8.0f);
                            if (mate.Order.Kind == OrderKind.Idle || mate.Order.Kind == OrderKind.Move || !IsAlreadyFightingCloseFoe(mate))
                            {
                                if (!mate.HasGuardPos)
                                {
                                    mate.GuardPos = new Vec2(mate.X, mate.Z);
                                    mate.HasGuardPos = true;
                                }
                                mate.IsAutoAcquireOrder = true;
                                mate.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = attacker.Id, HasTargetPos = true, TargetPos = new Vec2(attacker.X, attacker.Z) };
                                AssignUnitPath(mate, attacker.X, attacker.Z, true);
                            }
                        }
                    }
                }
                else if (TeamConstants.IsPlayableTeam(target.Team))
                {
                    if (attacker != null)
                    {
                        target.ProvokedTimer = MathF.Max(target.ProvokedTimer, 8.0f);
                        if (target.Order.Kind == OrderKind.Idle)
                        {
                            if (target.Stance == Stance.StandGround)
                            {
                                float meleePad = targetMeleeOnly ? (target.Radius + 0.45f) : 0f;
                                if (Hypot(attacker.X - target.X, attacker.Z - target.Z) <= GetEffectiveUnitRange(target) + attacker.Radius + meleePad)
                                {
                                    target.IsAutoAcquireOrder = true;
                                    target.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = attacker.Id, HasTargetPos = true, TargetPos = new Vec2(attacker.X, attacker.Z) };
                                }
                            }
                            else
                            {
                                if (!target.HasGuardPos)
                                {
                                    target.GuardPos = new Vec2(target.X, target.Z);
                                    target.HasGuardPos = true;
                                }
                                target.IsAutoAcquireOrder = true;
                                target.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = attacker.Id, HasTargetPos = true, TargetPos = new Vec2(attacker.X, attacker.Z) };
                                AssignUnitPath(target, attacker.X, attacker.Z, false);
                            }
                        }

                        // Nearby Ally Alert (8.5m) for AI teams or idle Aggressive allies
                        _spatial.QueryRadius(target.X, target.Z, 8.5f, Units, _retaliateScratch);
                        int uCount = Units.Count;
                        for (int k = 0; k < _retaliateScratch.Count; k++)
                        {
                            int idx = _retaliateScratch[k];
                            if ((uint)idx >= (uint)uCount) continue;
                            var ally = Units[idx];
                            if (ally.Id == target.Id || ally.Team != target.Team || ally.Hp <= 0f || ally.GarrisonedInId >= 0) continue;
                            if (ally.Order.Kind != OrderKind.Idle || ally.Kind == UnitKind.Villager || ally.Stance == Stance.StandGround) continue;
                            if (GameData.GetUnit(ally.Kind).Attack <= 0f) continue;
                            if (_humanTeams.Contains(ally.Team) && ally.Stance != Stance.Aggressive) continue;
                            if (IsAirborneUnit(attacker) && IsMeleeOnlyAttacker(ally.Kind)) continue;
                            ally.ProvokedTimer = MathF.Max(ally.ProvokedTimer, 8.0f);
                            if (!ally.HasGuardPos)
                            {
                                ally.GuardPos = new Vec2(ally.X, ally.Z);
                                ally.HasGuardPos = true;
                            }
                            ally.IsAutoAcquireOrder = true;
                            ally.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = attacker.Id, HasTargetPos = true, TargetPos = new Vec2(attacker.X, attacker.Z) };
                            AssignUnitPath(ally, attacker.X, attacker.Z, false);
                        }
                    }
                    else if (attackerTeam == TeamConstants.NeutralShumon && target.Order.Kind == OrderKind.Idle)
                    {
                        float retRange = MathF.Max(GetEffectiveUnitRange(target) + 4f, 12.0f);
                        var hostileAnimal = FindNearestHostileAnimal(target.X, target.Z, retRange);
                        if (hostileAnimal != null)
                        {
                            if (!target.HasGuardPos)
                            {
                                target.GuardPos = new Vec2(target.X, target.Z);
                                target.HasGuardPos = true;
                            }
                            target.ProvokedTimer = MathF.Max(target.ProvokedTimer, 8.0f);
                            target.IsAutoAcquireOrder = true;
                            target.Order = new UnitOrder { Kind = OrderKind.AttackAnimal, TargetId = hostileAnimal.Id, HasTargetPos = true, TargetPos = new Vec2(hostileAnimal.X, hostileAnimal.Z) };
                            if (target.Stance != Stance.StandGround) AssignUnitPath(target, hostileAnimal.X, hostileAnimal.Z, false);
                        }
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
                // Surviving villagers immediately shelter inside the home building & open light defensive fire!
                TriggerPeasantVillageAlarm(target, attackerTeam);

                // Annul Neutral Enterprise alliance/reward (check home enterprise -> nearest <= 26m -> any allied enterprise of attacker)
                NeutralEnterpriseEntity? affectedEnt = null;
                if (target.HomeEnterpriseId > 0 && _enterpriseById.TryGetValue(target.HomeEnterpriseId, out var homeEnt) && homeEnt.Status != 3)
                {
                    affectedEnt = homeEnt;
                }
                if (affectedEnt == null)
                {
                    float bestED = 26.0f;
                    for (int ei = 0; ei < Enterprises.Count; ei++)
                    {
                        var e = Enterprises[ei];
                        if (e.Status == 3) continue;
                        float d = Hypot(e.X - target.X, e.Z - target.Z);
                        if (d < bestED) { bestED = d; affectedEnt = e; }
                    }
                }
                if (affectedEnt == null)
                {
                    float bestAlliedD = float.PositiveInfinity;
                    for (int ei = 0; ei < Enterprises.Count; ei++)
                    {
                        var e = Enterprises[ei];
                        if (e.Status == 2 && e.AlliedTeam == attackerTeam)
                        {
                            float d = Hypot(e.X - target.X, e.Z - target.Z);
                            if (d < bestAlliedD) { bestAlliedD = d; affectedEnt = e; }
                        }
                    }
                }

                if (affectedEnt != null)
                {
                    if (affectedEnt.RewardGranted && affectedEnt.AlliedTeam == attackerTeam)
                    {
                        var ap = Players[attackerTeam];
                        ap.Resources.Wood = MathF.Max(0f, ap.Resources.Wood - affectedEnt.GrantedReward.Wood);
                        ap.Resources.Food = MathF.Max(0f, ap.Resources.Food - affectedEnt.GrantedReward.Food);
                        ap.Resources.Gold = MathF.Max(0f, ap.Resources.Gold - affectedEnt.GrantedReward.Gold);
                        ap.Resources.Stone = MathF.Max(0f, ap.Resources.Stone - affectedEnt.GrantedReward.Stone);
                        affectedEnt.RewardGranted = false;
                    }
                    // Kick all villagers currently assigned to this enterprise back to Idle
                    for (int ui = 0; ui < Units.Count; ui++)
                    {
                        var worker = Units[ui];
                        if (worker.Hp <= 0f || worker.Order.Kind != OrderKind.Gather) continue;
                        if (worker.Order.TargetId >= 0 && _buildingById.TryGetValue(worker.Order.TargetId, out var wb) &&
                            wb.EnterpriseId == affectedEnt.Id)
                        {
                            worker.Order = new UnitOrder { Kind = OrderKind.Idle };
                            worker.Waypoints.Clear();
                            worker.CarryAmount = 0f;
                            worker.GatherTool = VillagerTool.None;
                        }
                    }
                    affectedEnt.Status = 3; // Razed / Betrayed
                    affectedEnt.AlliedTeam = -1;
                    affectedEnt.ResourceRemaining = 0f;
                    affectedEnt.WorkersCount = 0;
                    AdjustAlignment(attackerTeam, -35f, $"Убийство мирного жителя «{affectedEnt.Name}» (+35 Они)");
                    EmitEvent(SimEventType.ToastNotice, attackerTeam, target.X, target.Y + 1.8f, target.Z, target.Id,
                        $"Вы убили мирного жителя «{affectedEnt.Name}»! Союз разорван, бонусы задания аннулированы (+35 Они)!");
                }
                else
                {
                    // Check if peasant belonged to a completed storm-repair hamlet quest & revoke reward
                    PeasantQuestState? affectedHamlet = null;
                    for (int qi = 0; qi < _peasantQuests.Count; qi++)
                    {
                        var pq = _peasantQuests[qi];
                        if (pq.Id == target.HomePeasantQuestId ||
                            (pq.Status == 2 && pq.RewardGranted && pq.AcceptedByTeam == attackerTeam &&
                             Hypot(pq.X - target.X, pq.Z - target.Z) <= 28.0f))
                        {
                            affectedHamlet = pq;
                            break;
                        }
                    }
                    if (affectedHamlet != null && affectedHamlet.RewardGranted && affectedHamlet.AcceptedByTeam == attackerTeam)
                    {
                        var ap = Players[attackerTeam];
                        ap.Resources.Wood = MathF.Max(0f, ap.Resources.Wood - affectedHamlet.GrantedReward.Wood);
                        ap.Resources.Food = MathF.Max(0f, ap.Resources.Food - affectedHamlet.GrantedReward.Food);
                        ap.Resources.Gold = MathF.Max(0f, ap.Resources.Gold - affectedHamlet.GrantedReward.Gold);
                        ap.Resources.Stone = MathF.Max(0f, ap.Resources.Stone - affectedHamlet.GrantedReward.Stone);
                        affectedHamlet.RewardGranted = false;
                        AdjustAlignment(attackerTeam, -35f, "Убийство мирного жителя (+35 Они)");
                        EmitEvent(SimEventType.ToastNotice, attackerTeam, target.X, target.Y + 1.8f, target.Z, target.Id,
                            "Вы убили мирного жителя! Бонусы задания аннулированы (+35 Они)!");
                    }
                    else
                    {
                        AdjustAlignment(attackerTeam, -20f, "Убийство мирного жителя (+20 Они)");
                        EmitEvent(SimEventType.ToastNotice, attackerTeam, target.X, target.Y + 1.8f, target.Z, target.Id,
                            "Вы убили мирного жителя! Карма сместилась к Они (+20 Они).");
                    }
                }
                EmitEvent(SimEventType.PeasantPlunder, attackerTeam, target.X, target.Y + 1.1f, target.Z, target.Id);
            }
            else if (target.Kind == UnitKind.Villager && TeamConstants.IsPlayableTeam(attackerTeam) && attackerTeam != creditTeam)
            {
                AdjustAlignment(attackerTeam, -18f, "Убийство крестьянина (+18 Они)");
            }

            CancelPendingAttack(target);
            target.Order = new UnitOrder { Kind = OrderKind.Idle };
            target.Waypoints.Clear();
            target.QueuedOrders.Clear();
            _unitStuckTimers.Remove(target.Id);
            _unitStuckCount.Remove(target.Id);
            _unitProgressCheck.Remove(target.Id);
            if (target.Team == TeamConstants.NeutralShumon && TeamConstants.IsPlayableTeam(attackerTeam))
                NotifyEnterpriseThreatKilled(target.Id, isAnimal: false, attackerTeam);
            target.GatherTool = VillagerTool.None;
            target.AnimState = UnitAnimState.Death;
            target.DeathTimer = 0f;
            target.Vx = 0f; target.Vz = 0f; target.KnockVx = 0f; target.KnockVz = 0f;
            target.IsCharged = false; target.Selected = false;

            // 1a. Release victim if a diving Akuryo died mid-possession or Onijutsu died mid-devour
            if (target.PossessingTargetId >= 0)
            {
                if (_unitById.TryGetValue(target.PossessingTargetId, out var possVic) && possVic.BeingPossessedById == target.Id)
                    possVic.BeingPossessedById = -1;
                target.PossessingTargetId = -1;
                target.PossessProgress = 0f;
            }
            if (target.DevourVictimId >= 0)
            {
                if (_unitById.TryGetValue(target.DevourVictimId, out var devVic) && devVic.DevouredByHeroId == target.Id)
                    devVic.DevouredByHeroId = -1;
                target.DevourVictimId = -1;
                target.DevourProgress = 0f;
                target.DevourChomped = false;
            }
            target.FeastVictimId = -1;
            target.FeastProgress = 0f;
            target.FeastHealed = false;
            target.DemonFeastTimer = 0f;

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

            // 3. 1.25s cinematic Demon Feast after mortal kill (STRICTLY ONE regular demon per corpse; Hero Onijutsu uses Skill 3 only!)
            if (!IsDemonUnit(target) && target.Kind != UnitKind.RamBombCart && !target.CorpseConsumed && target.DevouredByHeroId < 0)
            {
                UnitEntity? demonKiller = null;
                if (killerUnitId >= 0 && _unitById.TryGetValue(killerUnitId, out var k) &&
                    k.Hp > 0f && k.GarrisonedInId < 0 && IsRegularDemonUnit(k) &&
                    k.DemonFeastTimer <= 0f && k.FeastVictimId < 0 && k.PossessingTargetId < 0 && k.JorogumoEatTimer <= 0f &&
                    Hypot(k.X - target.X, k.Z - target.Z) <= 6.5f)
                {
                    demonKiller = k;
                }
                else
                {
                    _spatial.QueryRadius(target.X, target.Z, 6.5f, Units, _deathFeastScratch);
                    float bestD = 6.5f;
                    int unitCount = Units.Count;
                    for (int idx = 0; idx < _deathFeastScratch.Count; idx++)
                    {
                        int uIdx = _deathFeastScratch[idx];
                        if ((uint)uIdx >= (uint)unitCount) continue;
                        var d = Units[uIdx];
                        if (d.Hp <= 0f || d.GarrisonedInId >= 0 || !IsRegularDemonUnit(d)) continue;
                        if (d.DemonFeastTimer > 0f || d.FeastVictimId >= 0 || d.PossessingTargetId >= 0 || d.JorogumoEatTimer > 0f) continue;
                        if (d.Team != attackerTeam && !AreTeamsHostile(d.Team, target.Team)) continue;
                        float dist = Hypot(d.X - target.X, d.Z - target.Z);
                        if (dist <= bestD) { bestD = dist; demonKiller = d; }
                    }
                }

                if (demonKiller != null)
                    StartDemonCorpseFeast(demonKiller, target);
            }

            // Hero save & reset level on death + Shiro-Kansai fate-link
            if (stats.IsAltarHero)
            {
                creditPlayer.HasHeroSaved = false;
                creditPlayer.HeroSavedKind = target.Kind;
                creditPlayer.HeroSavedLevel = 1;
                creditPlayer.HeroSavedXp = 0f;
                target.HeroLevel = 1;
                target.HeroXp = 0f;
                if (target.Kind == UnitKind.HeroShiro)
                {
                    for (int i = 0; i < Units.Count; i++)
                    {
                        var dr = Units[i];
                        if (dr.Kind == UnitKind.KansaiDragon && dr.DragonOwnerHeroId == target.Id && dr.Hp > 0f)
                        {
                            dr.Hp = 0f; dr.AnimState = UnitAnimState.Death; dr.DeathTimer = 0f;
                            EmitEvent(SimEventType.UnitDied, dr.Team, dr.X, dr.Y + 1.2f, dr.Z, dr.Id, EnumCodec.ToKey(dr.Kind));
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
            else if (target.Kind != UnitKind.Daimyo && target.Kind != UnitKind.TerracottaWarrior && target.Kind != UnitKind.RamBombCart && !target.IsDemonCopy)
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
            EmitEvent(SimEventType.UnitDied, creditTeam, target.X, target.Y, target.Z, target.Id, EnumCodec.ToKey(target.Kind));
        }

        private void ApplyKnockback(UnitEntity target, float fromX, float fromZ, float impulse)
        {
            if (target.Hp <= 0f || target.GarrisonedInId >= 0 || target.InvulnerableTimer > 0f) return;
            if (!float.IsFinite(fromX) || !float.IsFinite(fromZ) || !float.IsFinite(impulse)) return;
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
            NotifyDiplomacyPartnerHit(attackerTeam, target.Team, target.Hp <= 0f);
            if (target.Hp > 0f && target.Team == TeamConstants.NeutralPeasants && TeamConstants.IsPlayableTeam(attackerTeam) && target.Kind != BuildingKind.Farm)
                TriggerPeasantBuildingAlarm(target, attackerTeam);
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
                    if (target.EnterpriseId > 0 && _enterpriseById.TryGetValue(target.EnterpriseId, out var burnedEnt) && burnedEnt.Status != 3)
                    {
                        if (burnedEnt.RewardGranted && burnedEnt.AlliedTeam == attackerTeam)
                        {
                            var ap = Players[attackerTeam];
                            ap.Resources.Wood = MathF.Max(0f, ap.Resources.Wood - burnedEnt.GrantedReward.Wood);
                            ap.Resources.Food = MathF.Max(0f, ap.Resources.Food - burnedEnt.GrantedReward.Food);
                            ap.Resources.Gold = MathF.Max(0f, ap.Resources.Gold - burnedEnt.GrantedReward.Gold);
                            ap.Resources.Stone = MathF.Max(0f, ap.Resources.Stone - burnedEnt.GrantedReward.Stone);
                            burnedEnt.RewardGranted = false;
                        }
                        for (int ui = 0; ui < Units.Count; ui++)
                        {
                            var worker = Units[ui];
                            if (worker.Hp <= 0f || worker.Order.Kind != OrderKind.Gather) continue;
                            if (worker.Order.TargetId >= 0 && _buildingById.TryGetValue(worker.Order.TargetId, out var wb) &&
                                wb.EnterpriseId == burnedEnt.Id)
                            {
                                worker.Order = new UnitOrder { Kind = OrderKind.Idle };
                                worker.Waypoints.Clear();
                                worker.CarryAmount = 0f;
                                worker.GatherTool = VillagerTool.None;
                            }
                        }
                        burnedEnt.Status = 3;
                        burnedEnt.AlliedTeam = -1;
                        burnedEnt.ResourceRemaining = 0f;
                        burnedEnt.WorkersCount = 0;
                    }
                    for (int qi = 0; qi < _peasantQuests.Count; qi++)
                    {
                        var pq = _peasantQuests[qi];
                        if (!pq.BuildingIds.Contains(target.Id)) continue;
                        if (pq.RewardGranted && pq.AcceptedByTeam == attackerTeam)
                        {
                            var ap = Players[attackerTeam];
                            ap.Resources.Wood = MathF.Max(0f, ap.Resources.Wood - pq.GrantedReward.Wood);
                            ap.Resources.Food = MathF.Max(0f, ap.Resources.Food - pq.GrantedReward.Food);
                            ap.Resources.Gold = MathF.Max(0f, ap.Resources.Gold - pq.GrantedReward.Gold);
                            ap.Resources.Stone = MathF.Max(0f, ap.Resources.Stone - pq.GrantedReward.Stone);
                            pq.RewardGranted = false;
                        }
                        pq.Status = 3;
                    }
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
                   target.Kind != UnitKind.HeroTanzen &&
                   target.Kind != UnitKind.Daimyo &&
                   target.Kind != UnitKind.KansaiDragon &&
                   !target.IsSquadCommander &&
                   !IsDemonUnit(target) &&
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
                    if (GameData.GetUnit(v.Kind).IsAltarHero || v.Kind == UnitKind.HeroTanzen || Hypot(v.X - u.X, v.Z - u.Z) > 8.5f)
                    {
                        v.DanceDrainedById = -1;
                        v.DanceTranceTimer = 0f;
                    }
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
                        GameData.GetUnit(v.Kind).IsAltarHero || v.Kind == UnitKind.HeroTanzen ||
                        v.Kind == UnitKind.KansaiDragon || IsAirborneUnit(v) || v.InvulnerableTimer > 0f ||
                        v.StealthTimer > 0f || IsTrojanDisguised(v) || v.DanceDrainedById >= 0)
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
                u.Y = Map.SampleHeight(u.X, u.Z) + MathF.Sin(p * MathF.PI) * 5.2f;
                u.Vx = 0f; u.Vz = 0f; u.AnimState = UnitAnimState.Leap;
                CancelPendingAttack(u);

                if (u.SuuibaLeapTimer <= 0f)
                {
                    u.X = u.SuuibaLeapEndX; u.Z = u.SuuibaLeapEndZ;
                    u.Y = Map.SampleHeight(u.X, u.Z);
                    ResolveSolidBuildingCollision(u);
                    u.AnimState = UnitAnimState.Attack;
                    u.AttackCooldown = 0.25f;
                    if (SunmoPeaceTimer <= 0f)
                    {
                        float totalDealt = 0f;
                        UnitEntity? bestLandedBackline = null;
                        float bestLandedDist = float.PositiveInfinity;
                        _spatial.QueryRadius(u.X, u.Z, 4.0f, Units, _suuibaScratch);
                        CopySpatialUnits(_suuibaScratch, _suuibaTargets);
                        for (int k = 0; k < _suuibaTargets.Count; k++)
                        {
                            var e = _suuibaTargets[k];
                            if (e.Hp <= 0f || !AreTeamsHostile(u.Team, e.Team) || e.Team == TeamConstants.NeutralPeasants || IsAirborneUnit(e)) continue;
                            float pHp = e.Hp;
                            float slamDmg = MathF.Max(1f, MathF.Round(ComputeUnitAttackOutput(u, e).damage * 1.15f));
                            ApplyDamageToUnit(e, slamDmg, DamageType.Melee, u.Team, 0.28f, false, u.Id);
                            ApplyKnockback(e, u.X, u.Z, 3.4f);
                            totalDealt += MathF.Max(0f, pHp - e.Hp);
                            if (e.Hp > 0f)
                            {
                                var eac = GameData.GetUnit(e.Kind).ArmorClasses;
                                bool isB = (eac & (ArmorClass.Siege | ArmorClass.Archer | ArmorClass.Gunpowder)) != 0;
                                float ed = Hypot(e.X - u.X, e.Z - u.Z) - (isB ? 4.0f : 0f);
                                if (ed < bestLandedDist) { bestLandedDist = ed; bestLandedBackline = e; }
                            }
                        }
                        if (totalDealt > 0f) u.Hp = MathF.Min(u.MaxHp, u.Hp + MathF.Round(totalDealt * 0.35f));
                        if (bestLandedBackline != null)
                        {
                            u.Order = new UnitOrder
                            {
                                Kind = OrderKind.AttackUnit,
                                TargetId = bestLandedBackline.Id,
                                HasTargetPos = true,
                                TargetPos = new Vec2(bestLandedBackline.X, bestLandedBackline.Z)
                            };
                            u.Waypoints.Clear();
                        }
                    }
                    EmitEvent(SimEventType.DemonSuuibaBloodNova, u.Team, u.X, u.Y + 0.9f, u.Z, u.Id);
                }
                return true;
            }

            if (u.SuuibaLeapCooldown <= 0f && SunmoPeaceTimer <= 0f && u.Stance != Stance.StandGround)
            {
                _spatial.QueryRadius(u.X, u.Z, 18.5f, Units, _suuibaScratch);
                UnitEntity? prey = null;
                float bestScore = float.NegativeInfinity;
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
                    if (d < 3.2f || d > 18.5f) continue;
                    bool isRamCart = e.Kind == UnitKind.RamBombCart;
                    var ac = GameData.GetUnit(e.Kind).ArmorClasses;
                    bool isSiege = (ac & ArmorClass.Siege) != 0;
                    bool isRanged = (ac & (ArmorClass.Archer | ArmorClass.Gunpowder)) != 0;
                    bool isMonk = (ac & ArmorClass.Monk) != 0;
                    if (!isRamCart && !isSiege && !isRanged && !isMonk) continue;
                    if (u.Order.Kind == OrderKind.Move && u.Order.HasTargetPos)
                    {
                        float toOrdX = u.Order.TargetPos.X - u.X;
                        float toOrdZ = u.Order.TargetPos.Z - u.Z;
                        float toPreyX = e.X - u.X;
                        float toPreyZ = e.Z - u.Z;
                        if (toOrdX * toPreyX + toOrdZ * toPreyZ <= 0f) continue;
                    }
                    float prio = isRamCart ? 36f : isSiege ? 30f : isRanged ? 22f : 12f;
                    float score = prio - d * 0.85f;
                    if (score > bestScore) { bestScore = score; prey = e; }
                }
                if (prey != null)
                {
                    float ldx = prey.X - u.X;
                    float ldz = prey.Z - u.Z;
                    float lLen = MathF.Max(0.1f, MathF.Sqrt(ldx * ldx + ldz * ldz));
                    float landX = Math.Clamp(prey.X + (ldx / lLen) * 1.15f, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                    float landZ = Math.Clamp(prey.Z + (ldz / lLen) * 1.15f, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                    if (!Nav.IsWorldWalkable(landX, landZ) || !IsSpotClearOfSolidBuildings(landX, landZ, u.Radius + 0.25f))
                    {
                        landX = Math.Clamp(prey.X, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                        landZ = Math.Clamp(prey.Z, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                    }
                    u.SuuibaLeapCooldown = 6.5f;
                    u.SuuibaLeapDuration = 0.62f;
                    u.SuuibaLeapTimer = 0.62f;
                    u.SuuibaLeapStartX = u.X; u.SuuibaLeapStartZ = u.Z;
                    u.SuuibaLeapEndX = landX;
                    u.SuuibaLeapEndZ = landZ;
                    u.Rotation = MathF.Atan2(landX - u.X, landZ - u.Z);
                    u.AnimState = UnitAnimState.Leap;
                    CancelPendingAttack(u);
                    EmitEvent(SimEventType.DemonSuuibaLeap, u.Team, u.X, u.Y + 0.5f, u.Z, u.Id);
                    return true;
                }
            }

            // Spontaneous Livestock/Deer Devour instinct: Suuiba loves eating livestock!
            u.SuuibaLivestockInstinctCooldown = MathF.Max(0f, u.SuuibaLivestockInstinctCooldown - dt);
            if (u.SuuibaLeapTimer <= 0f && SunmoPeaceTimer <= 0f && u.Stance != Stance.StandGround &&
                u.Order.Kind != OrderKind.AttackUnit && u.Order.Kind != OrderKind.AttackBuilding &&
                u.SuuibaLivestockInstinctCooldown <= 0f)
            {
                AnimalEntity? nearestDeer = null;
                float bestDeerDist = 11.5f;
                for (int ai = 0; ai < Animals.Count; ai++)
                {
                    var a = Animals[ai];
                    if (a.Dead || a.Hp <= 0f || a.Kind != NatureKind.Deer) continue;
                    float ad = Hypot(a.X - u.X, a.Z - u.Z);
                    if (ad <= bestDeerDist)
                    {
                        bestDeerDist = ad;
                        nearestDeer = a;
                    }
                }
                if (nearestDeer != null)
                {
                    if (bestDeerDist <= 2.55f)
                    {
                        nearestDeer.Hp = 0f;
                        nearestDeer.Dead = true;
                        nearestDeer.FoodRemaining = 0f;
                        nearestDeer.DeathTimer = 99f;
                        u.Hp = MathF.Min(u.MaxHp, u.Hp + 45f);
                        u.Rotation = MathF.Atan2(nearestDeer.X - u.X, nearestDeer.Z - u.Z);
                        u.AnimState = UnitAnimState.Attack;
                        u.SuuibaLivestockInstinctCooldown = 14.0f + _rng.NextFloat() * 8.0f;
                        if (u.Order.Kind == OrderKind.AttackAnimal && u.Order.TargetId == nearestDeer.Id)
                            u.Order = new UnitOrder { Kind = OrderKind.Idle };
                        EmitEvent(SimEventType.DemonFeastKill, u.Team, nearestDeer.X, nearestDeer.Y + 0.8f, nearestDeer.Z, u.Id);
                        EmitEvent(SimEventType.DemonSuuibaBloodNova, u.Team, nearestDeer.X, nearestDeer.Y + 0.7f, nearestDeer.Z, u.Id);
                        return true;
                    }
                    else if (u.Order.Kind != OrderKind.AttackAnimal)
                    {
                        if (_rng.NextFloat() < 0.45f)
                        {
                            u.SuuibaLivestockInstinctCooldown = 12.0f + _rng.NextFloat() * 6.0f;
                            u.Order = new UnitOrder
                            {
                                Kind = OrderKind.AttackAnimal,
                                TargetId = nearestDeer.Id,
                                HasTargetPos = true,
                                TargetPos = new Vec2(nearestDeer.X, nearestDeer.Z),
                            };
                            u.IsAutoAcquireOrder = true;
                            if (u.SuuibaLeapCooldown <= 0f && bestDeerDist >= 3.2f)
                            {
                                float ldx = nearestDeer.X - u.X;
                                float ldz = nearestDeer.Z - u.Z;
                                float lLen = MathF.Max(0.1f, MathF.Sqrt(ldx * ldx + ldz * ldz));
                                float landX = Math.Clamp(nearestDeer.X - (ldx / lLen) * 1.15f, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                                float landZ = Math.Clamp(nearestDeer.Z - (ldz / lLen) * 1.15f, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                                u.SuuibaLeapCooldown = 6.5f;
                                u.SuuibaLeapDuration = 0.55f;
                                u.SuuibaLeapTimer = 0.55f;
                                u.SuuibaLeapStartX = u.X; u.SuuibaLeapStartZ = u.Z;
                                u.SuuibaLeapEndX = landX; u.SuuibaLeapEndZ = landZ;
                                u.Rotation = MathF.Atan2(landX - u.X, landZ - u.Z);
                                u.AnimState = UnitAnimState.Leap;
                                CancelPendingAttack(u);
                                EmitEvent(SimEventType.DemonSuuibaLeap, u.Team, u.X, u.Y + 0.5f, u.Z, u.Id);
                                return true;
                            }
                            AssignUnitPath(u, nearestDeer.X, nearestDeer.Z, false);
                        }
                        else
                        {
                            u.SuuibaLivestockInstinctCooldown = 2.5f;
                        }
                    }
                }
            }
            return false;
        }

        private void NotifyDiplomacyPartnerHit(int attackerTeam, int targetTeam, bool killed)
        {
            if (!Config.DiplomacyMode || !TeamConstants.IsPlayableTeam(attackerTeam) || !TeamConstants.IsPlayableTeam(targetTeam))
                return;
            if (attackerTeam == targetTeam || !AreTeamsAllied(attackerTeam, targetTeam))
                return;

            string detail = $"{attackerTeam}:{targetTeam}:{Players[attackerTeam].Name}:{Players[targetTeam].Name}";
            if (_betrayalPromptCooldown[attackerTeam, targetTeam] <= 0f)
            {
                _betrayalPromptCooldown[attackerTeam, targetTeam] = killed ? 2.5f : 12.0f;
                EmitEvent(SimEventType.DiplomacyBetrayalWarning, targetTeam, 0f, 0f, 0f, attackerTeam, detail);
                EmitEvent(SimEventType.DiplomacyBetrayalWarning, attackerTeam, 0f, 0f, 0f, targetTeam, detail);
            }
            else if (killed && !_humanTeams.Contains(targetTeam))
            {
                // AI partner only tolerated a minor warning; killing a unit/building makes AI immediately break pact!
                BreakDiplomacy(targetTeam, attackerTeam);
            }
        }

        private bool TryTanzenDecapitateDemon(UnitEntity tanzen, UnitEntity target, bool guaranteed)
        {
            if (target.Hp <= 0f || !IsDemonUnit(target))
                return false;
            // Hero Onijutsu (and any Altar Hero) CANNOT be decapitated by Tanzen!
            if (target.Kind == UnitKind.HeroOnijutsu || GameData.GetUnit(target.Kind).IsAltarHero)
                return false;
            if (target.InvulnerableTimer > 0f && !guaranteed)
                return false;
            if (!guaranteed && _rng.NextInt(100) >= 30)
                return false;

            ApplyDamageToUnit(target, target.Hp + 99999f, DamageType.Spirit, tanzen.Team, 0.40f, false, tanzen.Id);
            EmitEvent(SimEventType.HeroTanzenDecapitate, tanzen.Team, target.X, target.Y + 1.15f, target.Z, tanzen.Id, target.Id.ToString());
            return true;
        }

        private bool UpdateTanzenAbilities(UnitEntity u, float dt)
        {
            if (u.TanzenAutoLeapCooldown > 0f) u.TanzenAutoLeapCooldown = MathF.Max(0f, u.TanzenAutoLeapCooldown - dt);

            // 1. Ultimate: Blood of Mujin duration, expiry, and 3.5s random enemy human devour
            if (u.TanzenDemonBloodTimer > 0f)
            {
                u.TanzenDemonBloodTimer = MathF.Max(0f, u.TanzenDemonBloodTimer - dt);
                u.TanzenBloodEatTimer -= dt;
                if (u.TanzenBloodEatTimer <= 0f)
                {
                    u.TanzenBloodEatTimer = 3.5f;
                    _spatial.QueryRadius(u.X, u.Z, 6.8f, Units, _cleaveScratch);
                    CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                    List<UnitEntity>? edibleHumans = null;
                    for (int k = 0; k < _cleaveTargets.Count; k++)
                    {
                        var v = _cleaveTargets[k];
                        if (v.Hp <= 0f || v.GarrisonedInId >= 0 || !AreTeamsHostile(u.Team, v.Team)) continue;
                        if (IsDemonUnit(v) || v.IsSquadCommander || v.Kind == UnitKind.Daimyo ||
                            v.Kind == UnitKind.TerracottaWarrior || v.Kind == UnitKind.KansaiDragon) continue;
                        var vStats = GameData.GetUnit(v.Kind);
                        if (vStats.IsAltarHero || vStats.HasClass(ArmorClass.Siege)) continue;
                        edibleHumans ??= new List<UnitEntity>(8);
                        edibleHumans.Add(v);
                    }
                    if (edibleHumans != null && edibleHumans.Count > 0)
                    {
                        var prey = edibleHumans[_rng.NextInt(edibleHumans.Count)];
                        u.Rotation = MathF.Atan2(prey.X - u.X, prey.Z - u.Z);
                        ApplyDamageToUnit(prey, prey.Hp + 99999f, DamageType.Spirit, u.Team, 0.35f, false, u.Id);
                        u.Hp = MathF.Min(u.MaxHp, u.Hp + 95f);
                        EmitEvent(SimEventType.HeroTanzenBloodEat, u.Team, prey.X, prey.Y + 0.9f, prey.Z, u.Id, prey.Id.ToString());
                    }
                }
                if (u.TanzenDemonBloodTimer <= 0f && u.TanzenBloodBonusHp > 0f)
                {
                    u.MaxHp = MathF.Max(1f, u.MaxHp - u.TanzenBloodBonusHp);
                    u.TanzenBloodBonusHp = 0f;
                    u.Hp = Math.Clamp(u.Hp, 1f, u.MaxHp);
                }
            }

            // 2. Skill 2: Whirlpool Blade Fury AoE water slash (Tanzen keeps moving freely!)
            if (u.TanzenSpinTimer > 0f)
            {
                u.TanzenSpinTimer = MathF.Max(0f, u.TanzenSpinTimer - dt);
                u.TanzenSpinTickTimer -= dt;
                if (u.TanzenSpinTickTimer <= 0f)
                {
                    u.TanzenSpinTickTimer = 0.35f;
                    int lvl = Math.Max(1, u.HeroLevel);
                    float spinDmg = 26f + lvl * 4f;
                    _spatial.QueryRadius(u.X, u.Z, 3.8f, Units, _cleaveScratch);
                    CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                    for (int k = 0; k < _cleaveTargets.Count; k++)
                    {
                        var e = _cleaveTargets[k];
                        if (e.Hp <= 0f || e.GarrisonedInId >= 0 || !AreTeamsHostile(u.Team, e.Team) || IsAirborneUnit(e)) continue;
                        if (Hypot(e.X - u.X, e.Z - u.Z) <= 3.7f + e.Radius * 0.4f)
                        {
                            float dHit = IsDemonUnit(e) ? spinDmg * 1.9f : spinDmg;
                            ApplyDamageToUnit(e, dHit, DamageType.Melee, u.Team, 0.16f, false, u.Id);
                        }
                    }
                    EmitEvent(SimEventType.HeroTanzenSpin, u.Team, u.X, u.Y + 0.85f, u.Z, u.Id, u.TanzenDemonBloodTimer > 0f ? "blood" : "");
                }
            }

            // 3. 0.5s Charged Water-Sword Windup -> Launch Leap!
            if (u.TanzenLeapWindupTimer > 0f)
            {
                u.TanzenLeapWindupTimer = MathF.Max(0f, u.TanzenLeapWindupTimer - dt);
                u.Vx = 0f; u.Vz = 0f;
                CancelPendingAttack(u);
                if (u.TanzenLeapTargetId >= 0 && _unitById.TryGetValue(u.TanzenLeapTargetId, out var lt) && lt.Hp > 0f && lt.GarrisonedInId < 0)
                {
                    u.TanzenLeapEndX = Math.Clamp(lt.X, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                    u.TanzenLeapEndZ = Math.Clamp(lt.Z, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                }
                float dxW = u.TanzenLeapEndX - u.X, dzW = u.TanzenLeapEndZ - u.Z;
                if (dxW * dxW + dzW * dzW > 0.01f) u.Rotation = MathF.Atan2(dxW, dzW);
                u.AnimState = UnitAnimState.Idle;
                u.Y = Map.SampleHeight(u.X, u.Z);
                if (u.TanzenLeapWindupTimer <= 0f)
                {
                    u.TanzenLeapDuration = 0.42f;
                    u.TanzenLeapTimer = 0.42f;
                    u.TanzenLeapStartX = u.X;
                    u.TanzenLeapStartZ = u.Z;
                    u.AnimState = UnitAnimState.Leap;
                    EmitEvent(SimEventType.HeroTanzenLeap, u.Team, u.X, u.Y + 0.8f, u.Z, u.Id);
                }
                return true;
            }

            // 4. Parabolic Dash-Leap & Double-Damage Demon-Cleaving Landing!
            if (u.TanzenLeapTimer > 0f)
            {
                float dur = MathF.Max(0.2f, u.TanzenLeapDuration);
                u.TanzenLeapTimer = MathF.Max(0f, u.TanzenLeapTimer - dt);
                if (u.TanzenLeapTimer > 0.08f && u.TanzenLeapTargetId >= 0 &&
                    _unitById.TryGetValue(u.TanzenLeapTargetId, out var ltTrack) && ltTrack.Hp > 0f && ltTrack.GarrisonedInId < 0)
                {
                    u.TanzenLeapEndX = Math.Clamp(ltTrack.X, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                    u.TanzenLeapEndZ = Math.Clamp(ltTrack.Z, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                }
                float p = Math.Clamp(1f - u.TanzenLeapTimer / dur, 0f, 1f);
                u.X = u.TanzenLeapStartX + (u.TanzenLeapEndX - u.TanzenLeapStartX) * p;
                u.Z = u.TanzenLeapStartZ + (u.TanzenLeapEndZ - u.TanzenLeapStartZ) * p;
                u.Y = Map.SampleHeight(u.X, u.Z) + MathF.Sin(p * MathF.PI) * 2.85f;
                u.AnimState = UnitAnimState.Leap;
                u.Vx = 0f; u.Vz = 0f;
                if (u.TanzenLeapTimer <= 0f)
                {
                    u.X = u.TanzenLeapEndX;
                    u.Z = u.TanzenLeapEndZ;
                    u.Y = Map.SampleHeight(u.X, u.Z);
                    int leapTargetId = u.TanzenLeapTargetId;
                    u.TanzenLeapIsSkill1 = false;
                    u.TanzenLeapTargetId = -1;

                    // Skill 1 / Leap: STRICTLY SINGLE-TARGET ONLY (ZERO AoE splash!)
                    UnitEntity? singleTarget = null;
                    if (leapTargetId >= 0 && _unitById.TryGetValue(leapTargetId, out var ltExact) &&
                        ltExact.Hp > 0f && ltExact.GarrisonedInId < 0 &&
                        AreTeamsHostile(u.Team, ltExact.Team) && !IsAirborneUnit(ltExact) &&
                        Hypot(ltExact.X - u.X, ltExact.Z - u.Z) <= 4.6f + ltExact.Radius * 0.5f)
                    {
                        singleTarget = ltExact;
                    }
                    else
                    {
                        _spatial.QueryRadius(u.X, u.Z, 4.2f, Units, _cleaveScratch);
                        CopySpatialUnits(_cleaveScratch, _cleaveTargets);
                        float bestDist = float.MaxValue;
                        for (int k = 0; k < _cleaveTargets.Count; k++)
                        {
                            var e = _cleaveTargets[k];
                            if (e.Hp <= 0f || e.GarrisonedInId >= 0 || !AreTeamsHostile(u.Team, e.Team) || IsAirborneUnit(e)) continue;
                            float d = Hypot(e.X - u.X, e.Z - u.Z);
                            if (d > 4.0f + e.Radius * 0.5f) continue;
                            if (d < bestDist)
                            {
                                bestDist = d;
                                singleTarget = e;
                            }
                        }
                    }

                    if (singleTarget != null)
                    {
                        bool decapitated = IsDemonUnit(singleTarget) && TryTanzenDecapitateDemon(u, singleTarget, guaranteed: true);
                        if (!decapitated)
                        {
                            float leapDmg = MathF.Round(ComputeUnitAttackOutput(u, singleTarget).damage * 2.0f);
                            ApplyDamageToUnit(singleTarget, leapDmg, DamageType.Melee, u.Team, 0.34f, false, u.Id);
                            if (singleTarget.Hp > 0f) ApplyKnockback(singleTarget, u.X, u.Z, 5.4f);
                        }
                    }
                    u.HeroCastAnimState = UnitAnimState.Attack2;
                    u.HeroCastAnimTimer = 0.28f;
                    EmitEvent(SimEventType.HeroTanzenWaterSlash, u.Team, u.X, u.Y + 1.0f, u.Z, u.Id, u.TanzenDemonBloodTimer > 0f ? "blood|leap_cleave" : "leap_cleave");
                }
                return true;
            }

            // 5. Passive Demon Hunter Auto-Leap: spots nearby Demon (2.4..11.5m), prepares 0.5s then leaps!
            if (u.TanzenAutoLeapCooldown <= 0f && SunmoPeaceTimer <= 0f && u.Stance != Stance.StandGround &&
                u.StunTimer <= 0f && u.GrappledByAnimalId < 0)
            {
                UnitEntity? nearDemon = null;
                float bestD = 11.5f;
                _spatial.QueryRadius(u.X, u.Z, 11.5f, Units, _cleaveScratch);
                int uCount = Units.Count;
                for (int k = 0; k < _cleaveScratch.Count; k++)
                {
                    int idx = _cleaveScratch[k];
                    if ((uint)idx >= (uint)uCount) continue;
                    var cand = Units[idx];
                    if (cand.Hp <= 0f || cand.GarrisonedInId >= 0 || !AreTeamsHostile(u.Team, cand.Team) ||
                        cand.StealthTimer > 0f || IsTrojanDisguised(cand) || !IsDemonUnit(cand) || IsAirborneUnit(cand)) continue;
                    float d = Hypot(cand.X - u.X, cand.Z - u.Z);
                    if (d >= 2.4f && d < bestD) { bestD = d; nearDemon = cand; }
                }
                if (nearDemon != null)
                {
                    u.TanzenAutoLeapCooldown = 7.5f;
                    u.TanzenLeapWindupTimer = 0.50f;
                    u.TanzenLeapTargetId = nearDemon.Id;
                    u.TanzenLeapEndX = Math.Clamp(nearDemon.X, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                    u.TanzenLeapEndZ = Math.Clamp(nearDemon.Z, -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                    u.TanzenLeapIsSkill1 = false;
                    CancelPendingAttack(u);
                    u.Waypoints.Clear();
                    u.Vx = 0f; u.Vz = 0f;
                    u.Rotation = MathF.Atan2(u.TanzenLeapEndX - u.X, u.TanzenLeapEndZ - u.Z);
                    EmitEvent(SimEventType.HeroTanzenWindup, u.Team, u.X, u.Y + 0.9f, u.Z, u.Id);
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
            bool flaming = isFlaming || kind == ProjectileKind.Boulder || kind == ProjectileKind.DragonFireball || kind == ProjectileKind.OniMagmaRock || kind == ProjectileKind.FireBomb;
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
                else if (p.TargetType == PendingTargetType.Animal && _animalById.TryGetValue(p.TargetId, out var ta) && !ta.Dead)
                    p.TargetPos = new Vec3(ta.X, ta.Y + 0.75f, ta.Z);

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

                    // Hero Tanzen Skill 2 (Whirlpool Blade Fury): deflects incoming hostile projectiles back!
                    bool deflected = false;
                    for (int ti = 0; ti < Units.Count; ti++)
                    {
                        var tu2 = Units[ti];
                        if (tu2.Kind != UnitKind.HeroTanzen || tu2.Hp <= 0f || tu2.TanzenSpinTimer <= 0f) continue;
                        if (p.Team >= 0 && !AreTeamsHostile(tu2.Team, p.Team)) continue;
                        if (p.SourceUnitId == tu2.Id) continue;
                        float pdx = p.Pos.X - tu2.X, pdz = p.Pos.Z - tu2.Z;
                        if (pdx * pdx + pdz * pdz <= 3.85f * 3.85f && MathF.Abs(p.Pos.Y - (tu2.Y + 1.1f)) <= 4.2f)
                        {
                            int origShooterId = p.SourceUnitId;
                            Vec3 backTarget = new(
                                tu2.X + (p.StartPos.X - tu2.X),
                                MathF.Max(Map.SampleHeight(p.StartPos.X, p.StartPos.Z) + 0.9f, p.StartPos.Y),
                                tu2.Z + (p.StartPos.Z - tu2.Z));
                            int newTargetId = -1;
                            PendingTargetType newTargetType = PendingTargetType.Ground;
                            if (origShooterId >= 0 && _unitById.TryGetValue(origShooterId, out var shooter) && shooter.Hp > 0f && AreTeamsHostile(tu2.Team, shooter.Team))
                            {
                                newTargetId = shooter.Id;
                                newTargetType = PendingTargetType.Unit;
                                backTarget = new Vec3(shooter.X, shooter.Y + 0.9f, shooter.Z);
                            }
                            p.Team = tu2.Team;
                            p.SourceUnitId = tu2.Id;
                            p.StartPos = p.Pos;
                            p.TargetPos = backTarget;
                            p.TargetId = newTargetId;
                            p.TargetType = newTargetType;
                            p.Progress = 0.02f;
                            p.Speed *= 1.25f;
                            EmitEvent(SimEventType.HeroTanzenDeflect, tu2.Team, p.Pos.X, p.Pos.Y, p.Pos.Z, tu2.Id);
                            deflected = true;
                            break;
                        }
                    }
                    if (deflected) continue;
                }
            }
        }

        private void ResolveProjectileImpact(ProjectileEntity p)
        {
            bool isCannon = (p.Kind == ProjectileKind.Boulder);
            bool isPureFireProj = p.Kind == ProjectileKind.DragonFireball || p.Kind == ProjectileKind.OniMagmaRock || p.Kind == ProjectileKind.FireBomb;
            bool isFireProj = p.IsFlaming || isCannon || isPureFireProj;
            float burnDps = p.Kind == ProjectileKind.DragonFireball ? 16f : (p.Kind == ProjectileKind.FireBomb ? 11f : (isCannon ? 9f : 8f));
            float effKnockback = isCannon ? MathF.Max(p.KnockbackForce, 3.8f) : p.KnockbackForce;
            if (p.SplashRadius > 0.1f)
            {
                _spatial.QueryRadius(p.TargetPos.X, p.TargetPos.Z, p.SplashRadius + 1.0f, Units, _projSplashScratch);
                CopySpatialUnits(_projSplashScratch, _projSplashTargets);
                for (int k = 0; k < _projSplashTargets.Count; k++)
                {
                    var u = _projSplashTargets[k];
                    bool hostile = p.Team < 0 || AreTeamsHostile(p.Team, u.Team) ||
                        (p.Team == TeamConstants.NeutralPeasants && TeamConstants.IsPlayableTeam(u.Team));
                    if (u.Hp <= 0f || !hostile) continue;
                    float d = Hypot(u.X - p.TargetPos.X, u.Z - p.TargetPos.Z);
                    if (d <= p.SplashRadius + u.Radius)
                    {
                        float falloff = 1f - (d / (p.SplashRadius + u.Radius)) * 0.45f;
                        ApplyDamageToUnit(u, MathF.Max(1f, MathF.Round(p.Damage * falloff)), p.DamageType, p.Team, 0.22f, isPureFireProj, p.SourceUnitId);
                        if (isCannon && u.Hp <= 0f)
                        {
                            EmitEvent(SimEventType.CorpseBlastLaunch, Math.Max(0, p.Team), p.TargetPos.X, p.TargetPos.Y, p.TargetPos.Z, u.Id);
                        }
                        if (u.Hp > 0f)
                        {
                            if (p.EffectSlow > 0f) u.SlowTimer = MathF.Max(u.SlowTimer, p.EffectSlow);
                            if (isFireProj) IgniteUnit(u, p.EffectBurn > 0f ? p.EffectBurn : (isCannon ? 1.5f : 4.0f), burnDps, p.Team, p.SourceUnitId);
                            else if (p.EffectBurn > 0f) IgniteUnit(u, p.EffectBurn, burnDps, p.Team, p.SourceUnitId);
                            if (p.EffectStun > 0f) u.StunTimer = MathF.Max(u.StunTimer, p.EffectStun);
                            if (effKnockback > 0f) ApplyKnockback(u, p.TargetPos.X, p.TargetPos.Z, effKnockback);
                        }
                    }
                }
                for (int j = 0; j < Buildings.Count; j++)
                {
                    var b = Buildings[j];
                    if (b.Hp <= 0f || (p.Team >= 0 && !AreTeamsHostile(p.Team, b.Team))) continue;
                    if (Hypot(b.X - p.TargetPos.X, b.Z - p.TargetPos.Z) <= p.SplashRadius + b.Radius)
                        ApplyDamageToBuilding(b, p.Damage + p.BonusVsBuilding, p.DamageType, p.Team);
                }
                if (p.TargetType == PendingTargetType.Animal && _animalById.TryGetValue(p.TargetId, out var taSplash) && !taSplash.Dead)
                {
                    UnitEntity? srcSplash = (p.SourceUnitId >= 0 && _unitById.TryGetValue(p.SourceUnitId, out var suSplash)) ? suSplash : null;
                    ApplyDamageToAnimal(taSplash, p.Damage, srcSplash);
                }
            }
            else if (p.TargetType == PendingTargetType.Unit && _unitById.TryGetValue(p.TargetId, out var u) && u.Hp > 0f)
            {
                ApplyDamageToUnit(u, p.Damage, p.DamageType, p.Team, 0.22f, isPureFireProj, p.SourceUnitId);
                if (isCannon && u.Hp <= 0f)
                {
                    EmitEvent(SimEventType.CorpseBlastLaunch, Math.Max(0, p.Team), p.TargetPos.X, p.TargetPos.Y, p.TargetPos.Z, u.Id);
                }
                if (u.Hp > 0f)
                {
                    if (p.EffectSlow > 0f) u.SlowTimer = MathF.Max(u.SlowTimer, p.EffectSlow);
                    if (isFireProj) IgniteUnit(u, p.EffectBurn > 0f ? p.EffectBurn : (isCannon ? 1.5f : 4.0f), burnDps, p.Team, p.SourceUnitId);
                    else if (p.EffectBurn > 0f) IgniteUnit(u, p.EffectBurn, burnDps, p.Team, p.SourceUnitId);
                    if (p.EffectStun > 0f) u.StunTimer = MathF.Max(u.StunTimer, p.EffectStun);
                    if (effKnockback > 0f) ApplyKnockback(u, p.StartPos.X, p.StartPos.Z, effKnockback);
                }
            }
            else if (p.TargetType == PendingTargetType.Building && _buildingById.TryGetValue(p.TargetId, out var b) && b.Hp > 0f)
            {
                ApplyDamageToBuilding(b, p.Damage + p.BonusVsBuilding, p.DamageType, p.Team);
            }
            else if (p.TargetType == PendingTargetType.Animal && _animalById.TryGetValue(p.TargetId, out var ta) && !ta.Dead)
            {
                UnitEntity? src = (p.SourceUnitId >= 0 && _unitById.TryGetValue(p.SourceUnitId, out var su)) ? su : null;
                ApplyDamageToAnimal(ta, p.Damage, src);
            }
            string projDetail = isCannon
                ? "cannon_explode"
                : (p.Kind == ProjectileKind.FireBomb
                    ? "fire_bomb"
                    : (isFireProj ? "fire:" + EnumCodec.ToKey(p.Kind) : EnumCodec.ToKey(p.Kind)));
            if (p.Kind == ProjectileKind.Arrow || p.Kind == ProjectileKind.ShiroArrow)
            {
                float fdx = p.TargetPos.X - p.StartPos.X;
                float fdz = p.TargetPos.Z - p.StartPos.Z;
                if (p.TargetType == PendingTargetType.Unit && p.TargetId >= 0)
                {
                    projDetail = string.Create(CultureInfo.InvariantCulture,
                        $"{(isFireProj ? "fire_arrow_unit:" : "arrow_unit:")}{p.TargetId}:{fdx:F2},{fdz:F2}");
                }
                else
                {
                    projDetail = string.Create(CultureInfo.InvariantCulture,
                        $"{(isFireProj ? "fire_arrow_ground:" : "arrow_ground:")}{fdx:F2},{fdz:F2}");
                }
            }
            EmitEvent(SimEventType.ProjectileHit, Math.Max(0, p.Team), p.TargetPos.X, p.TargetPos.Y, p.TargetPos.Z, p.Id, projDetail);
        }

        private static float GetProjectileArcHeight(ProjectileKind k) => k switch
        {
            ProjectileKind.Boulder => 2.4f,
            ProjectileKind.FireBomb => 3.1f,
            ProjectileKind.MusketBall => 0.15f,
            ProjectileKind.Shuriken => 0.3f,
            ProjectileKind.HuntingSpear => 0.85f,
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
            if (attacker != null && attacker.StealthTimer > 0f)
                attacker.StealthTimer = 0f;
            animal.Hp = MathF.Max(0f, animal.Hp - damage);
            animal.HitFlashTimer = 0.22f;
            if (animal.Hp > 0f && animal.Kind == NatureKind.Deer && attacker != null)
            {
                float fdx = animal.X - attacker.X;
                float fdz = animal.Z - attacker.Z;
                float fLen = Hypot(fdx, fdz);
                Vec2 awayDir = fLen > 1e-4f
                    ? new Vec2(fdx / fLen, fdz / fLen)
                    : new Vec2(MathF.Sin(animal.Rotation), MathF.Cos(animal.Rotation));
                animal.FleeTimer = 4.2f;
                animal.FleeDir = awayDir;
                animal.HasTargetPos = false;

                for (int i = 0; i < Animals.Count; i++)
                {
                    var other = Animals[i];
                    if (other.Id == animal.Id || other.Dead || other.Kind != NatureKind.Deer) continue;
                    if (Hypot(other.X - animal.X, other.Z - animal.Z) <= 6.5f)
                    {
                        other.FleeTimer = MathF.Max(other.FleeTimer, 3.0f);
                        other.FleeDir = awayDir;
                        other.HasTargetPos = false;
                    }
                }
            }
            if (animal.Hp > 0f && animal.IsHostile && attacker != null && attacker.Hp > 0f &&
                TeamConstants.IsPlayableTeam(attacker.Team))
            {
                animal.ProvokedTimer = 10.0f;
                bool canHitAttacker = !IsAirborneUnit(attacker) || animal.Kind == NatureKind.Tengu || animal.Kind == NatureKind.Kitsune;
                if (canHitAttacker && Hypot(attacker.X - animal.HomePos.X, attacker.Z - animal.HomePos.Z) <= 28.0f)
                    animal.TargetUnitId = attacker.Id;

                // Alert nearby hostile packmates within 12.5m so archers cannot free-pick a wolf pack one by one!
                for (int i = 0; i < Animals.Count; i++)
                {
                    var mate = Animals[i];
                    if (mate.Id == animal.Id || mate.Dead || !mate.IsHostile) continue;
                    if (Hypot(mate.X - animal.X, mate.Z - animal.Z) <= 12.5f)
                    {
                        mate.ProvokedTimer = MathF.Max(mate.ProvokedTimer, 10.0f);
                        bool mateCanHit = !IsAirborneUnit(attacker) || mate.Kind == NatureKind.Tengu || mate.Kind == NatureKind.Kitsune;
                        if (mate.TargetUnitId < 0 && mateCanHit &&
                            Hypot(attacker.X - mate.HomePos.X, attacker.Z - mate.HomePos.Z) <= 28.0f)
                        {
                            mate.TargetUnitId = attacker.Id;
                        }
                    }
                }
            }
            if (animal.Hp <= 0f)
            {
                animal.Dead = true;
                animal.DeathTimer = 0f;
                animal.TargetUnitId = -1;
                animal.FleeTimer = 0f;
                animal.Vx = 0f;
                animal.Vz = 0f;
                animal.AnimState = UnitAnimState.Death;
                if (animal.GrappleTargetId >= 0 && _unitById.TryGetValue(animal.GrappleTargetId, out var g))
                    g.GrappledByAnimalId = -1;

                if (animal.Kind == NatureKind.Deer && attacker != null && attacker.Kind == UnitKind.DemonSuuiba)
                {
                    animal.FoodRemaining = 0f;
                    animal.DeathTimer = 99f;
                    attacker.Hp = MathF.Min(attacker.MaxHp, attacker.Hp + 45f);
                    attacker.SuuibaLivestockInstinctCooldown = 14.0f + _rng.NextFloat() * 8.0f;
                    EmitEvent(SimEventType.DemonFeastKill, attacker.Team, animal.X, animal.Y + 0.8f, animal.Z, attacker.Id);
                    EmitEvent(SimEventType.DemonSuuibaBloodNova, attacker.Team, animal.X, animal.Y + 0.7f, animal.Z, attacker.Id);
                }
                else if (animal.Kind == NatureKind.Deer)
                {
                    animal.FoodRemaining = animal.FoodRemaining > 1f ? animal.FoodRemaining : 260f;
                    var carcass = new ResourceNode
                    {
                        Id = _nextId++,
                        Kind = NatureKind.Deer,
                        ResourceKind = ResourceKind.Food,
                        X = animal.X,
                        Y = animal.Y,
                        Z = animal.Z,
                        Rotation = animal.Rotation,
                        Scale = 1.0f,
                        Amount = animal.FoodRemaining,
                        MaxAmount = animal.FoodRemaining,
                        Radius = 0.85f,
                        Depleted = false,
                    };
                    Resources.Add(carcass);
                    _resourceById[carcass.Id] = carcass;
                    animal.CarcassNodeId = carcass.Id;

                    if (attacker != null && attacker.Hp > 0f && attacker.Kind == UnitKind.Villager && TeamConstants.IsPlayableTeam(attacker.Team))
                        AssignGatherNode(attacker, carcass);

                    int attackerTeam = attacker != null ? attacker.Team : -1;
                    for (int i = 0; i < Units.Count; i++)
                    {
                        var v = Units[i];
                        if (v.Hp <= 0f || v.Kind != UnitKind.Villager) continue;
                        if (attacker != null && v.Id == attacker.Id) continue;
                        if (v.Order.Kind == OrderKind.AttackAnimal && v.Order.TargetId == animal.Id &&
                            (attackerTeam < 0 || v.Team == attackerTeam))
                        {
                            AssignGatherNode(v, carcass);
                        }
                    }
                }
                else if (attacker != null && TeamConstants.IsPlayableTeam(attacker.Team))
                {
                    if (animal.Kind == NatureKind.Wolf)
                    {
                        GrantHeroXpNear(attacker.Team, animal.X, animal.Z, 25f);
                        NotifyEnterpriseThreatKilled(animal.Id, isAnimal: true, attacker.Team);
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
                if (a.Dead)
                {
                    a.DeathTimer += dt;
                    // Classic AoE2 carcass rot: dead harvestable game gently loses 0.65 food/sec until despawn
                    if (a.Kind == NatureKind.Deer && a.FoodRemaining > 0f)
                    {
                        a.FoodRemaining = MathF.Max(0f, a.FoodRemaining - 0.65f * dt);
                        if (a.CarcassNodeId >= 0 && _resourceById.TryGetValue(a.CarcassNodeId, out var cNode) && !cNode.Depleted)
                        {
                            float nextAmt = MathF.Min(a.FoodRemaining, MathF.Max(0f, cNode.Amount - 0.65f * dt));
                            cNode.Amount = nextAmt;
                            a.FoodRemaining = nextAmt;
                            if (cNode.Amount <= 0.05f)
                            {
                                cNode.Amount = 0f;
                                cNode.Depleted = true;
                                a.FoodRemaining = 0f;
                            }
                        }
                    }
                    else if (a.Kind != NatureKind.Deer && a.DeathTimer >= 3.2f)
                    {
                        _animalById.Remove(a.Id);
                        Animals.RemoveAt(i);
                        i--;
                    }
                    continue;
                }
                if (a.HitFlashTimer > 0f) a.HitFlashTimer = MathF.Max(0f, a.HitFlashTimer - dt);
                if (a.AttackCooldown > 0f) a.AttackCooldown = MathF.Max(0f, a.AttackCooldown - dt);
                if (a.SpecialCooldown > 0f) a.SpecialCooldown = MathF.Max(0f, a.SpecialCooldown - dt);
                if (a.ProvokedTimer > 0f) a.ProvokedTimer = MathF.Max(0f, a.ProvokedTimer - dt);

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

                if (a.Kind == NatureKind.Deer)
                {
                    if (a.FleeTimer <= 0.1f)
                    {
                        _spatial.QueryRadius(a.X, a.Z, 5.8f, Units, _spatialScratch);
                        int uCount = Units.Count;
                        UnitEntity? spookUnit = null;
                        float spookDist = 5.8f;
                        for (int k = 0; k < _spatialScratch.Count; k++)
                        {
                            int idx = _spatialScratch[k];
                            if ((uint)idx >= (uint)uCount) continue;
                            var u = Units[idx];
                            if (u.Hp <= 0f || u.GarrisonedInId >= 0 || u.StealthTimer > 0f || IsTrojanDisguised(u)) continue;
                            float d = Hypot(u.X - a.X, u.Z - a.Z);
                            if (d <= spookDist) { spookDist = d; spookUnit = u; }
                        }
                        if (spookUnit != null)
                        {
                            float dx = a.X - spookUnit.X;
                            float dz = a.Z - spookUnit.Z;
                            float len = Hypot(dx, dz);
                            a.FleeDir = len > 1e-4f
                                ? new Vec2(dx / len, dz / len)
                                : new Vec2(MathF.Sin(a.Rotation), MathF.Cos(a.Rotation));
                            a.FleeTimer = 2.6f;
                            a.HasTargetPos = false;
                        }
                    }

                    if (a.FleeTimer > 0f)
                    {
                        a.FleeTimer = MathF.Max(0f, a.FleeTimer - dt);
                        float dirX = a.FleeDir.X;
                        float dirZ = a.FleeDir.Z;
                        float dLen = Hypot(dirX, dirZ);
                        if (dLen < 1e-4f) { dirX = MathF.Sin(a.Rotation); dirZ = MathF.Cos(a.Rotation); }
                        else { dirX /= dLen; dirZ /= dLen; }

                        float hx = a.HomePos.X - a.X;
                        float hz = a.HomePos.Z - a.Z;
                        float dHome = Hypot(hx, hz);
                        if (dHome > 28f)
                        {
                            dirX = dirX * 0.68f + (hx / dHome) * 0.32f;
                            dirZ = dirZ * 0.68f + (hz / dHome) * 0.32f;
                            float nLen = Hypot(dirX, dirZ);
                            if (nLen > 1e-4f) { dirX /= nLen; dirZ /= nLen; }
                        }

                        float stepDist = 5.0f * dt;
                        float baseAng = MathF.Atan2(dirX, dirZ);
                        bool moved = false;
                        for (int s = 0; s < DeerFleeSteerAngles.Length; s++)
                        {
                            float ang = baseAng + DeerFleeSteerAngles[s];
                            float ux = MathF.Sin(ang);
                            float uz = MathF.Cos(ang);
                            float probeX = Math.Clamp(a.X + ux * MathF.Max(stepDist, 0.9f), -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            float probeZ = Math.Clamp(a.Z + uz * MathF.Max(stepDist, 0.9f), -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            float nx = Math.Clamp(a.X + ux * stepDist, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            float nz = Math.Clamp(a.Z + uz * stepDist, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            if (!Map.IsWater(probeX, probeZ) && Nav.IsWorldWalkable(probeX, probeZ) &&
                                !Map.IsWater(nx, nz) && Nav.IsWorldWalkable(nx, nz))
                            {
                                float vx = ux * 5.0f;
                                float vz = uz * 5.0f;
                                a.X = nx;
                                a.Z = nz;
                                a.Y = Map.SampleHeight(a.X, a.Z);
                                a.Vx = vx;
                                a.Vz = vz;
                                a.Rotation = MathF.Atan2(vx, vz);
                                a.FleeDir = new Vec2(ux, uz);
                                a.AnimState = UnitAnimState.Run;
                                moved = true;
                                break;
                            }
                        }
                        if (!moved)
                        {
                            a.Vx = 0f;
                            a.Vz = 0f;
                            a.AnimState = UnitAnimState.Idle;
                        }
                        if (a.FleeTimer <= 0f)
                            a.WanderTimer = 2.5f + _rng.NextFloat() * 3.5f;
                        continue;
                    }

                    // Calm grazing / occasional short 2.5m calm wander
                    if (a.HasTargetPos)
                    {
                        float wdx = a.TargetPos.X - a.X;
                        float wdz = a.TargetPos.Z - a.Z;
                        float wDist = Hypot(wdx, wdz);
                        if (wDist <= 0.35f)
                        {
                            a.HasTargetPos = false;
                            a.Vx = 0f; a.Vz = 0f;
                            a.AnimState = UnitAnimState.Idle;
                            a.WanderTimer = 3.0f + _rng.NextFloat() * 4.5f;
                        }
                        else
                        {
                            float vx = (wdx / wDist) * 1.3f;
                            float vz = (wdz / wDist) * 1.3f;
                            float nx = Math.Clamp(a.X + vx * dt, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            float nz = Math.Clamp(a.Z + vz * dt, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            if (!Map.IsWater(nx, nz) && Nav.IsWorldWalkable(nx, nz))
                            {
                                a.X = nx;
                                a.Z = nz;
                                a.Y = Map.SampleHeight(a.X, a.Z);
                                a.Vx = vx;
                                a.Vz = vz;
                                a.Rotation = MathF.Atan2(vx, vz);
                                a.AnimState = UnitAnimState.Walk;
                            }
                            else
                            {
                                a.HasTargetPos = false;
                                a.Vx = 0f; a.Vz = 0f;
                                a.AnimState = UnitAnimState.Idle;
                                a.WanderTimer = 2.5f + _rng.NextFloat() * 3.5f;
                            }
                        }
                    }
                    else
                    {
                        a.Vx = 0f; a.Vz = 0f;
                        a.AnimState = UnitAnimState.Idle;
                        a.WanderTimer -= dt;
                        if (a.WanderTimer <= 0f)
                        {
                            float ang = _rng.NextFloat() * MathF.PI * 2f;
                            float rad = 1.4f + _rng.NextFloat() * 1.1f;
                            float tx = Math.Clamp(a.X + MathF.Cos(ang) * rad, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            float tz = Math.Clamp(a.Z + MathF.Sin(ang) * rad, -MapData.MapHalf + 4f, MapData.MapHalf - 4f);
                            if (Hypot(tx - a.HomePos.X, tz - a.HomePos.Z) > 26f)
                            {
                                tx = a.X + (a.HomePos.X - a.X) * 0.15f;
                                tz = a.Z + (a.HomePos.Z - a.Z) * 0.15f;
                            }
                            if (!Map.IsWater(tx, tz) && Nav.IsWorldWalkable(tx, tz))
                            {
                                a.TargetPos = new Vec2(tx, tz);
                                a.HasTargetPos = true;
                            }
                            else
                            {
                                a.WanderTimer = 2.5f + _rng.NextFloat() * 3.5f;
                            }
                        }
                    }
                    continue;
                }

                if (a.IsHostile)
                {
                    // Guard territory: Mythic Yokai (7.5m aggro / 12m leash), Fierce Wild Wolves (8.5m aggro / 14m leash),
                    // expanding to 28m leash when provoked by ranged/magic fire so archers cannot cheese them!
                    float aggroRad = a.IsMythic ? 7.5f : 8.5f;
                    float leashRad = a.ProvokedTimer > 0f ? 28.0f : (a.IsMythic ? 12.0f : 14.0f);
                    bool canHitAir = a.Kind == NatureKind.Tengu || a.Kind == NatureKind.Kitsune;
                    UnitEntity? prey = null;
                    float bestD = float.PositiveInfinity;

                    if (a.TargetUnitId >= 0)
                    {
                        if (_unitById.TryGetValue(a.TargetUnitId, out var curTarget) &&
                            curTarget.Hp > 0f && curTarget.GarrisonedInId < 0 &&
                            TeamConstants.IsPlayableTeam(curTarget.Team) && curTarget.StealthTimer <= 0f && !IsTrojanDisguised(curTarget) &&
                            (!IsAirborneUnit(curTarget) || canHitAir) &&
                            Hypot(curTarget.X - a.HomePos.X, curTarget.Z - a.HomePos.Z) <= leashRad &&
                            Hypot(a.X - a.HomePos.X, a.Z - a.HomePos.Z) <= leashRad)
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
                        _spatial.QueryRadius(a.HomePos.X, a.HomePos.Z, aggroRad, Units, _spatialScratch);
                        int uCount = Units.Count;
                        for (int k = 0; k < _spatialScratch.Count; k++)
                        {
                            int idx = _spatialScratch[k];
                            if ((uint)idx >= (uint)uCount) continue;
                            var u = Units[idx];
                            if (!TeamConstants.IsPlayableTeam(u.Team) || u.Hp <= 0f || u.GarrisonedInId >= 0 || u.StealthTimer > 0f || IsTrojanDisguised(u)) continue;
                            if (IsAirborneUnit(u) && !canHitAir) continue;
                            if (Hypot(u.X - a.HomePos.X, u.Z - a.HomePos.Z) > aggroRad) continue;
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
                                a.AttackCooldown = a.Kind == NatureKind.Wolf ? 1.35f : 1.65f;
                                a.AttackCounter++;
                                if (a.Kind == NatureKind.Wolf)
                                {
                                    ApplyDamageToUnit(prey, a.AttackDamage, DamageType.Melee, TeamConstants.NeutralShumon);
                                    EmitEvent(SimEventType.MeleeHit, TeamConstants.NeutralShumon, prey.X, prey.Y + 0.7f, prey.Z, a.Id, "wolf_bite");
                                }
                                else if (a.Kind == NatureKind.Oni)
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
                            float spd = a.Kind == NatureKind.Wolf ? 4.4f : 3.6f;
                            float nx = a.X + ((prey.X - a.X) / MathF.Max(0.01f, bestD)) * spd * dt;
                            float nz = a.Z + ((prey.Z - a.Z) / MathF.Max(0.01f, bestD)) * spd * dt;
                            if (Hypot(nx - a.HomePos.X, nz - a.HomePos.Z) > leashRad)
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
                    EmitEvent(SimEventType.TreasureClaimed, u.Team, tr.X, tr.Y + 1.2f, tr.Z, tr.Id, $"{tr.Name}|{BuildTreasureRewardSummary(tr)}");
                    break;
                }
            }
        }

        // =========================================================================
        // SPATIAL TARGET FINDERS
        // =========================================================================

        private UnitEntity? FindNearestHostileUnit(
            float x, float z, int myTeam, float maxRange, float minRange, bool canHitAir,
            bool allowNeutralShumon = true, bool prioritizeCombat = false, bool canTargetTrojan = false)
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
                if (u.StealthTimer > 0f || (!canTargetTrojan && IsTrojanDisguised(u))) continue;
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

        // =========================================================================
        // TROJAN RAM BOMB CART (STEALTH DISGUISE & EXPLOSIVE DETONATION)
        // =========================================================================

        internal static bool IsTrojanDisguised(UnitEntity u) => u.Kind == UnitKind.RamBombCart;
        internal static bool IsTrojanDisguisedFor(UnitEntity target, UnitKind attackerKind) =>
            IsTrojanDisguised(target) && attackerKind != UnitKind.DemonSuuiba && attackerKind != UnitKind.RamBombCart;

        public int DetonateCarts(IReadOnlyList<int> unitIds)
        {
            int count = 0;
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (_unitById.TryGetValue(unitIds[i], out var u) && u.Kind == UnitKind.RamBombCart && u.Hp > 0f && u.GarrisonedInId < 0)
                {
                    DetonateRamBombCart(u);
                    count++;
                }
            }
            return count;
        }

        private bool CheckRamBombCartContactDetonation(UnitEntity cart)
        {
            if (cart.Hp <= 0f || cart.Kind != UnitKind.RamBombCart || cart.GarrisonedInId >= 0) return false;
            int orderedUnitId = cart.Order.Kind == OrderKind.AttackUnit ? cart.Order.TargetId : -1;
            int orderedBldgId = cart.Order.Kind == OrderKind.AttackBuilding ? cart.Order.TargetId : -1;
            _spatial.QueryRadius(cart.X, cart.Z, cart.Radius + 2.2f, Units, _cleaveScratch);
            int uCount = Units.Count;
            for (int k = 0; k < _cleaveScratch.Count; k++)
            {
                int idx = _cleaveScratch[k];
                if ((uint)idx >= (uint)uCount) continue;
                var enemy = Units[idx];
                if (enemy.Id == cart.Id || enemy.Hp <= 0f || enemy.GarrisonedInId >= 0 || IsAirborneUnit(enemy)) continue;
                if (enemy.Team == TeamConstants.NeutralEdoia || enemy.Team == TeamConstants.NeutralQuest) continue;
                bool isExplicitTarget = enemy.Id == orderedUnitId;
                if (!isExplicitTarget && (!AreTeamsHostile(cart.Team, enemy.Team) || enemy.Team == TeamConstants.NeutralPeasants)) continue;
                if (Hypot(enemy.X - cart.X, enemy.Z - cart.Z) <= cart.Radius + enemy.Radius + 0.95f)
                {
                    DetonateRamBombCart(cart);
                    return true;
                }
            }
            for (int bi = 0; bi < Buildings.Count; bi++)
            {
                var b = Buildings[bi];
                if (b.Hp <= 0f || b.Team == TeamConstants.NeutralEdoia || b.Team == TeamConstants.NeutralQuest) continue;
                bool isExplicitTarget = b.Id == orderedBldgId;
                if (!isExplicitTarget && (!AreTeamsHostile(cart.Team, b.Team) || b.Team == TeamConstants.NeutralPeasants)) continue;
                if (ComputeDistanceToBuildingSurface(b, cart.X, cart.Z) <= cart.Radius + 1.05f)
                {
                    DetonateRamBombCart(cart);
                    return true;
                }
            }
            return false;
        }

        private void DetonateRamBombCart(UnitEntity cart, bool fromDeath = false, int killerTeam = -1, int killerUnitId = -1)
        {
            if (cart.Kind != UnitKind.RamBombCart || cart.AnimState == UnitAnimState.Death) return;
            if (!fromDeath && cart.Hp <= 0f) return;
            float cx = cart.X, cy = cart.Y, cz = cart.Z;
            int team = cart.Team;
            int cartId = cart.Id;

            cart.Vx = 0f;
            cart.Vz = 0f;
            cart.Waypoints.Clear();
            cart.QueuedOrders.Clear();
            cart.Hp = 0f;
            cart.AnimState = UnitAnimState.Death;
            HandleUnitDeath(cart, killerTeam >= 0 ? killerTeam : team, killerUnitId);

            // Massive AoE blast vs ALL units (enemies, NeutralPeasants, AND own/allied units! 265 dmg with 55% edge falloff)
            const float unitBlastRad = 6.0f;
            _spatial.QueryRadius(cx, cz, unitBlastRad, Units, _cleaveScratch);
            var localTargets = new List<UnitEntity>(_cleaveScratch.Count);
            CopySpatialUnits(_cleaveScratch, localTargets);
            for (int k = 0; k < localTargets.Count; k++)
            {
                var u = localTargets[k];
                if (u.Id == cartId || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                if (u.Team == TeamConstants.NeutralEdoia || u.Team == TeamConstants.NeutralQuest) continue;
                if (u.Team != team && AreTeamsAllied(team, u.Team)) continue;
                float d = Hypot(u.X - cx, u.Z - cz);
                float falloff = Math.Clamp(1.0f - 0.45f * (d / unitBlastRad), 0.55f, 1.0f);
                ApplyDamageToUnit(u, MathF.Round(265f * falloff), DamageType.Siege, team, 0.36f, false, cartId);
                if (u.Hp > 0f)
                {
                    IgniteUnit(u, 3.5f, 9f, team, cartId);
                    ApplyKnockback(u, cx, cz, 4.2f * falloff);
                }
            }

            // Devastating Siege bonus vs ALL buildings (enemies, NeutralPeasants incl. storm-damaged houses, AND own buildings — NEVER teammates!)
            const float bldgBlastRad = 6.6f;
            for (int bi = Buildings.Count - 1; bi >= 0; bi--)
            {
                var b = Buildings[bi];
                if (b.Hp <= 0f || b.Team == TeamConstants.NeutralEdoia || b.Team == TeamConstants.NeutralQuest) continue;
                if (b.Team != team && AreTeamsAllied(team, b.Team)) continue;
                float edgeD = ComputeDistanceToBuildingSurface(b, cx, cz);
                if (edgeD <= bldgBlastRad)
                {
                    float bFalloff = Math.Clamp(1.0f - 0.35f * (edgeD / bldgBlastRad), 0.65f, 1.0f);
                    ApplyDamageToBuilding(b, MathF.Round(680f * bFalloff), DamageType.Siege, team);
                }
            }

            EmitEvent(SimEventType.RamCartExplode, team, cx, cy + 0.6f, cz, cartId);
        }
    }
}
