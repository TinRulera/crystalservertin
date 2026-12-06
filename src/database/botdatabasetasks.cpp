/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include "database/botdatabasetasks.hpp"

#include "game/scheduling/dispatcher.hpp"

BotDatabaseTasks &g_botDatabaseTasks() {
	static BotDatabaseTasks instance(Database::getInstance());
	return instance;
}

void BotDatabaseTasks::ensureStartedLocked() {
	if (worker_.joinable()) {
		return;
	}
	worker_ = std::jthread([this](const std::stop_token &token) { run(token); });
}

void BotDatabaseTasks::execute(const std::string &query, const std::function<void(DBResult_ptr, bool)> &callback /* nullptr */) {
	{
		std::scoped_lock lock(mutex_);
		ensureStartedLocked();
		queue_.push_back(Job { query, callback, false });
	}
	cv_.notify_one();
}

void BotDatabaseTasks::store(const std::string &query, const std::function<void(DBResult_ptr, bool)> &callback /* nullptr */) {
	{
		std::scoped_lock lock(mutex_);
		ensureStartedLocked();
		queue_.push_back(Job { query, callback, true });
	}
	cv_.notify_one();
}

void BotDatabaseTasks::run(const std::stop_token &token) {
	while (true) {
		Job job;
		{
			std::unique_lock lock(mutex_);
			if (!cv_.wait(lock, token, [&] { return !queue_.empty(); })) {
				return;
			}
			job = std::move(queue_.front());
			queue_.pop_front();
		}

		if (job.isStore) {
			DBResult_ptr result = db_.storeQuery(job.query);
			if (job.callback != nullptr) {
				g_dispatcher().addEvent([callback = std::move(job.callback), result]() { callback(result, result != nullptr); }, "BotDatabaseTasks::store");
			}
		} else {
			bool success = db_.executeQuery(job.query);
			if (job.callback != nullptr) {
				g_dispatcher().addEvent([callback = std::move(job.callback), success]() { callback(nullptr, success); }, "BotDatabaseTasks::execute");
			}
		}
	}
}
