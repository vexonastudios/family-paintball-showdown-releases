class_name PaintballMatchResults
extends RefCounted
## Pure winner, scoreboard, and positive-award calculations for match rules.

const TEAM_MODE := 0
const FREE_FOR_ALL_MODE := 1
const TEAM_RED := 1
const TEAM_BLUE := 2
const TEAM_RED_NAME := "Red"
const TEAM_BLUE_NAME := "Blue"


static func round_winner_ids(settings: Dictionary, team_scores: Dictionary, players: Dictionary) -> Array:
	if _uses_teams(settings):
		var red := int(team_scores[TEAM_RED_NAME])
		var blue := int(team_scores[TEAM_BLUE_NAME])
		if red == blue:
			return []
		return [TEAM_RED_NAME if red > blue else TEAM_BLUE_NAME]
	var best := -1
	var winners: Array[int] = []
	for raw_id in players.keys():
		var peer_id := int(raw_id)
		var score := int((players[peer_id] as Dictionary)["round_score"])
		if score > best:
			best = score
			winners = [peer_id]
		elif score == best:
			winners.append(peer_id)
	return winners


static func round_winner_text(settings: Dictionary, players: Dictionary, winners: Array) -> String:
	if winners.is_empty():
		return "Round Draw - great playing!"
	if _uses_teams(settings):
		return "%s Team wins the round!" % str(winners[0])
	if winners.size() > 1:
		return "Round Draw - shared top score!"
	return "%s wins the round!" % str((players[int(winners[0])] as Dictionary)["name"])


static func match_winner_text(
		settings: Dictionary,
		players: Dictionary,
		team_round_wins: Dictionary,
		team_match_scores: Dictionary
	) -> String:
	if _uses_teams(settings):
		var red_wins := int(team_round_wins[TEAM_RED_NAME])
		var blue_wins := int(team_round_wins[TEAM_BLUE_NAME])
		if red_wins == blue_wins:
			var red_score := int(team_match_scores[TEAM_RED_NAME])
			var blue_score := int(team_match_scores[TEAM_BLUE_NAME])
			if red_score == blue_score:
				return "Match Draw - both teams shine!"
			return "%s Team wins the match!" % (TEAM_RED_NAME if red_score > blue_score else TEAM_BLUE_NAME)
		return "%s Team wins the match!" % (TEAM_RED_NAME if red_wins > blue_wins else TEAM_BLUE_NAME)
	var best_wins := -1
	var best_score := -1
	var winners: Array[int] = []
	for raw_id in players.keys():
		var peer_id := int(raw_id)
		var state := players[peer_id] as Dictionary
		var wins := int(state["round_wins"])
		var score := int(state["score"])
		if wins > best_wins or wins == best_wins and score > best_score:
			best_wins = wins
			best_score = score
			winners = [peer_id]
		elif wins == best_wins and score == best_score:
			winners.append(peer_id)
	if winners.size() != 1:
		return "Match Draw - shared top score!"
	return "%s wins the match!" % str((players[winners[0]] as Dictionary)["name"])


static func scoreboard(settings: Dictionary, players: Dictionary, team_scores: Dictionary, match_total: bool) -> Dictionary:
	if _uses_teams(settings):
		return {
			"Red Team": int(team_scores[TEAM_RED_NAME]),
			"Blue Team": int(team_scores[TEAM_BLUE_NAME]),
		}
	var result: Dictionary = {}
	var ids: Array = players.keys()
	ids.sort()
	for raw_id in ids:
		var state := players[raw_id] as Dictionary
		result[str(state["name"])] = int(state["score"] if match_total else state["round_score"])
	return result


static func awards(settings: Dictionary, players: Dictionary) -> Dictionary:
	var most_tags_value := -1
	var most_tags_names: Array[String] = []
	var best_accuracy := -1.0
	var accurate_names: Array[String] = []
	for state_variant in players.values():
		var state := state_variant as Dictionary
		var tags := int(state["tags"])
		var shots := int(state["shots"])
		var player_name := str(state["name"])
		if tags > most_tags_value:
			most_tags_value = tags
			most_tags_names = [player_name]
		elif tags == most_tags_value:
			most_tags_names.append(player_name)
		if shots >= 1:
			var accuracy := float(int(state["hits"])) / float(shots)
			if accuracy > best_accuracy + 0.0001:
				best_accuracy = accuracy
				accurate_names = [player_name]
			elif absf(accuracy - best_accuracy) <= 0.0001:
				accurate_names.append(player_name)
	var teamwork := "Every player brought great energy"
	if _uses_teams(settings):
		var red_contributors := _team_contributors(players, TEAM_RED)
		var blue_contributors := _team_contributors(players, TEAM_BLUE)
		if red_contributors > blue_contributors:
			teamwork = "Red Team"
		elif blue_contributors > red_contributors:
			teamwork = "Blue Team"
		else:
			teamwork = "Both teams"
	return {
		"most_accurate": ", ".join(accurate_names) if not accurate_names.is_empty() else "Great aiming all around",
		"most_tags": ", ".join(most_tags_names) if most_tags_value > 0 else "Everyone contributed",
		"best_teamwork": teamwork,
	}


static func _team_contributors(players: Dictionary, team: int) -> int:
	var result := 0
	for state_variant in players.values():
		var state := state_variant as Dictionary
		if int(state["team"]) == team and int(state["tags"]) > 0:
			result += 1
	return result


static func _uses_teams(settings: Dictionary) -> bool:
	return int(settings.get("mode", TEAM_MODE)) != FREE_FOR_ALL_MODE
