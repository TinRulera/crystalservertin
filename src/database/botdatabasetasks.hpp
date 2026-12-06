/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#pragma once

#include "database/database.hpp"

#include <condition_variable>
#include <deque>
#include <functional>
#include <mutex>
#include <thread>

// Serializes bot queries on a dedicated worker using the CrystalServer connection pool.
class BotDatabaseTasks {
public:
	explicit BotDatabaseTasks(Database &db) :
		db_(db) { }
	~BotDatabaseTasks() = default;

	BotDatabaseTasks(const BotDatabaseTasks &) = delete;
	BotDatabaseTasks &operator=(const BotDatabaseTasks &) = delete;

	void execute(const std::string &query, const std::function<void(DBResult_ptr, bool)> &callback = nullptr);
	void store(const std::string &query, const std::function<void(DBResult_ptr, bool)> &callback = nullptr);

private:
	struct Job {
		std::string query;
		std::function<void(DBResult_ptr, bool)> callback;
		bool isStore = false;
	};

	// Caller holds mutex_. Start the worker on the first query.
	void ensureStartedLocked();
	void run(const std::stop_token &token);

	Database &db_;
	std::mutex mutex_;
	std::condition_variable_any cv_;
	std::deque<Job> queue_;
	std::jthread worker_;
};

// Exported accessor (main binary, resolved by libbot_engine.so via -rdynamic).
BotDatabaseTasks &g_botDatabaseTasks();
