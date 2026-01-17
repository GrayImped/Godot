extends CharacterBody2D
class_name Character

# Attributes (1-20 range as per GDD)
var strength: int = 10
var agility: int = 10
var intelligence: int = 10
var charisma: int = 10

# Skills (0-100 range)
var skills = {
    # Combat
    "sword": 0.0,
    "spear": 0.0,
    "shield": 0.0,
    "axe": 0.0,
    "hammer": 0.0,
    "bow": 0.0,
    "crossbow": 0.0,
    "riding": 0.0,
    # Stealth
    "stealth": 0.0,
    "assassination": 0.0,
    "theft": 0.0,
    # Production
    "blacksmithing": 0.0,
    "engineering": 0.0,
    "alchemy": 0.0,
    "cooking": 0.0,
    # Harvesting
    "mining": 0.0,
    "farming": 0.0,
    "logging": 0.0,
    # Intellectual
    "science": 0.0,
    "medicine": 0.0,
    "navigation": 0.0,
    # Other
    "athletics": 0.0
}

# Inventory
var inventory: Array[Item] = []
var current_weight: float = 0.0

# Stats
var current_health: float = 100.0

# Derived stats
var max_health: float:
    get: return 100.0 + (strength * 10.0)

var move_speed: float:
    get: return 200.0 + (agility * 5.0)

var carry_capacity: float:
    get: return 50.0 + (strength * 5.0) + (skills["athletics"] * 2.0)

func _ready():
    pass

func _physics_process(_delta):
    pass

func get_skill_efficiency(skill_name: String, tool_bonus: float = 0.0, station_bonus: float = 0.0) -> float:
    if not skills.has(skill_name):
        return 0.0
    
    var skill_level = skills[skill_name]
    var attribute_value = _get_relevant_attribute_for_skill(skill_name)
    
    # GDD Formula: Efficiency = (SkillLevel * 1.0) + (Attribute * 2.0) + (ToolBonus) + (StationBonus)
    return (skill_level * 1.0) + (attribute_value * 2.0) + tool_bonus + station_bonus

func _get_relevant_attribute_for_skill(skill_name: String) -> int:
    match skill_name:
        "sword", "spear", "shield", "axe", "hammer", "mining", "blacksmithing", "logging", "athletics":
            return strength
        "bow", "crossbow", "riding", "stealth", "assassination", "theft", "engineering":
            return agility
        "science", "medicine", "alchemy", "navigation":
            return intelligence
        "farming", "cooking": 
            return intelligence # Or mixed, but GDD says INT affects quality of production.
        _:
            return intelligence

func add_skill_xp(skill_name: String, amount: float):
    if not skills.has(skill_name):
        return
    
    # Simplified XP logic for now
    skills[skill_name] = clamp(skills[skill_name] + amount, 0, 100)

func add_item(item: Item) -> bool:
    if current_weight + item.weight > carry_capacity:
        return false
    
    inventory.append(item)
    current_weight += item.weight
    return true

func remove_item(item: Item) -> bool:
    var index = inventory.find(item)
    if index != -1:
        inventory.remove_at(index)
        current_weight -= item.weight
        return true
    return false

# Combat
func attack(target: Character, skill_name: String = "sword"):
    var attack_roll = randi_range(1, 20) + (skills[skill_name] / 5.0) + (agility / 2.0)
    var defense_roll = target.get_defense_roll()
    
    if attack_roll >= defense_roll:
        var damage = calculate_damage(skill_name)
        target.take_damage(damage)

func get_defense_roll() -> float:
    # Simplified: rand(1, 20) + (ShieldSkill / 5) + (AGI / 2)
    var shield_skill = skills.get("shield", 0.0)
    return randi_range(1, 20) + (shield_skill / 5.0) + (agility / 2.0)

func calculate_damage(skill_name: String) -> float:
    # GDD: FinalDamage = BaseDamage * StrengthMod * (1 - ArmorProb) + Crit
    # For now, very simplified
    var base_damage = 10.0 # Should come from weapon
    var strength_mod = 1.0 + (strength - 10.0) / 20.0
    return base_damage * strength_mod

func take_damage(amount: float):
    current_health -= amount
    if current_health <= 0:
        die()

func die():
    EventManager.emit_character_died(self)
    queue_free()
