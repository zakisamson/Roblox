--!strict
--[[
	Types
	Shared Luau type definitions used for documentation and editor
	autocompletion. This module has no runtime behaviour.
]]

export type PlayerStatus = "ALIVE" | "ELIMINATED"

export type MatchState =
	"WAITING"
	| "STARTING"
	| "ROUND_INTRO"
	| "QUESTION_START"
	| "QUESTION_ACTIVE"
	| "QUESTION_EVALUATION"
	| "ELIMINATION"
	| "MATCH_END"
	| "RESULTS"
	| "RETURN_TO_LOBBY"

-- Lobby & Mode Selection SDD v1.0 §8.1 / §8.2
export type LobbyPlayerState = "LOBBY" | "READY" | "LOCKED" | "DISPATCHING" | "IN_MATCH"

export type QueueState =
	"WAITING_FOR_PLAYERS"
	| "COUNTDOWN"
	| "LOCKED"
	| "DISPATCHING"
	| "COOLDOWN"
	| "DISABLED"

export type ModeId = "BattleGround" | "CasualStage" | "RankedRace"

export type ReadyRequest = {
	modeId: ModeId,
}

export type Question = {
	id: string,
	category: string,
	difficulty: number,
	statement: string,
	answer: boolean,
	explanation: string,
	enabled: boolean,
}

export type PlayerMatchData = {
	userId: number,
	displayName: string,
	health: number,
	score: number,
	streak: number,
	highestStreak: number,
	correctAnswers: number,
	incorrectAnswers: number,
	unansweredQuestions: number,
	status: PlayerStatus,
	survivalTime: number,
	currentQuestionId: string?,
	hasAnswered: boolean,
}

export type AnswerPayload = {
	questionId: string,
	answer: boolean,
}

export type Reward = {
	id: string,
	name: string,
	rarity: string,
}

export type PlayerData = {
	version: number,
	statistics: {
		totalMatches: number,
		totalWins: number,
		totalPodiums: number,
		totalQuestionsAnswered: number,
		totalCorrectAnswers: number,
		highestStreak: number,
		totalScore: number,
	},
	collection: {
		books: { Reward },
		equippedBook: string?,
	},
}

return {}
