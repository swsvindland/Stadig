package dev.svindland.stadig.health

import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.aggregate.AggregateMetric
import androidx.health.connect.client.aggregate.AggregationResult
import androidx.health.connect.client.aggregate.AggregationResultGroupedByDuration
import androidx.health.connect.client.aggregate.AggregationResultGroupedByPeriod
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.HeartRateVariabilityRmssdRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.request.AggregateGroupByDurationRequest
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ChangesTokenRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.response.ChangesResponse
import androidx.health.connect.client.response.InsertRecordsResponse
import androidx.health.connect.client.response.ReadRecordResponse
import androidx.health.connect.client.response.ReadRecordsResponse
import androidx.health.connect.client.time.TimeRangeFilter
import java.time.Instant
import java.time.LocalDateTime
import kotlin.reflect.KClass

/** The library's client as a list of what it was asked, answering what a test gives it. What the gateway never asks for fails. */
internal class FakeHealthConnectClient(
    var allowed: Set<String> = HealthKind.entries.mapTo(mutableSetOf(), HealthKind::permission),
) : HealthConnectClient,
    PermissionController {
    val reads = mutableListOf<ReadRecordsRequest<*>>()
    val totals = mutableListOf<AggregateRequest>()
    val days = mutableListOf<AggregateGroupByPeriodRequest>()
    val inserted = mutableListOf<Record>()
    val deleted = mutableListOf<Pair<KClass<out Record>, List<String>>>()

    /** How many records came with each call to insert some. */
    val inserts = mutableListOf<Int>()

    /** What there is of each type, the newest first, and the token the last page of them ends with. */
    var records: Map<KClass<out Record>, List<Record>> = emptyMap()
    var token: (ReadRecordsRequest<*>) -> String? = { null }
    var total: (AggregateRequest) -> AggregationResult = { result() }
    var daily: (AggregateGroupByPeriodRequest) -> List<AggregationResultGroupedByPeriod> = { emptyList() }

    /** When there's a record the library won't build, by its type: a page with one on it throws. */
    var unbuildable: Map<KClass<out Record>, List<Instant>> = emptyMap()

    /** Called before anything is answered, with what's asked: to throw what Health Connect throws, or to take its time. */
    var before: suspend (Any) -> Unit = {}

    /** Called with the app's own ids of what's to be deleted, before any of it is. */
    var deletes: suspend (List<String>) -> Unit = {}

    override val permissionController get() = this

    override suspend fun getGrantedPermissions(): Set<String> {
        before("granted")
        return allowed
    }

    @Suppress("UNCHECKED_CAST")
    override suspend fun <T : Record> readRecords(request: ReadRecordsRequest<T>): ReadRecordsResponse<T> {
        reads += request
        before(request.recordType)
        require(unbuildable[request.recordType].orEmpty().none { request.timeRangeFilter.holds(it) }) { "No length" }
        val inRange =
            records[request.recordType].orEmpty().filter { request.timeRangeFilter.holds(it.start) }
        val from = request.pageToken?.toIntOrNull() ?: 0
        val to = from + request.pageSize
        val page = inRange.drop(from).take(request.pageSize) as List<T>
        return ReadRecordsResponse(page, if (to < inRange.size) "$to" else token(request))
    }

    /** Null for what no test asks for by its time. */
    private val Record.start: Instant? get() =
        when (this) {
            is ExerciseSessionRecord -> startTime
            is SleepSessionRecord -> startTime
            is HeartRateVariabilityRmssdRecord -> time
            else -> null
        }

    /** Both ends count, as in Android's own. */
    private fun TimeRangeFilter.holds(time: Instant?): Boolean {
        if (time == null) return true
        return (startTime?.let { time >= it } ?: true) && (endTime?.let { time <= it } ?: true)
    }

    override suspend fun aggregate(request: AggregateRequest): AggregationResult {
        totals += request
        before(request)
        return total(request)
    }

    override suspend fun aggregateGroupByPeriod(
        request: AggregateGroupByPeriodRequest,
    ): List<AggregationResultGroupedByPeriod> {
        days += request
        before(request)
        return daily(request)
    }

    override suspend fun insertRecords(records: List<Record>): InsertRecordsResponse {
        inserts += records.size
        // Whole or not at all, as Health Connect takes them.
        records.forEach { before(it) }
        inserted += records
        return InsertRecordsResponse(records.map { "id" })
    }

    override suspend fun deleteRecords(
        recordType: KClass<out Record>,
        recordIdsList: List<String>,
        clientRecordIdsList: List<String>,
    ) {
        check(recordIdsList.isEmpty()) { "What the app saved is found by the app's own id" }
        before(recordType)
        deletes(clientRecordIdsList)
        deleted += recordType to clientRecordIdsList
    }

    override suspend fun revokeAllPermissions() = notAsked()

    override suspend fun updateRecords(records: List<Record>) = notAsked()

    override suspend fun deleteRecords(
        recordType: KClass<out Record>,
        timeRangeFilter: TimeRangeFilter,
    ) = notAsked()

    override suspend fun <T : Record> readRecord(
        recordType: KClass<T>,
        recordId: String,
    ): ReadRecordResponse<T> = notAsked()

    override suspend fun aggregateGroupByDuration(
        request: AggregateGroupByDurationRequest,
    ): List<AggregationResultGroupedByDuration> = notAsked()

    override suspend fun getChangesToken(request: ChangesTokenRequest): String = notAsked()

    override suspend fun getChanges(changesToken: String): ChangesResponse = notAsked()

    private fun notAsked(): Nothing = error("The gateway doesn't ask for this")

    companion object {
        /** Totals as the library gives them. It keeps the way to make one to itself. */
        fun result(vararg values: Pair<AggregateMetric<*>, Number>): AggregationResult {
            val whole = values.filter { it.second is Long }.associate { (metric, value) -> metric.key to value }
            val parts = values.filter { it.second is Double }.associate { (metric, value) -> metric.key to value }
            return AggregationResult::class.java.constructors
                .first { it.parameterCount == 3 }
                .newInstance(whole, parts, emptySet<Any>()) as AggregationResult
        }

        fun day(
            start: LocalDateTime,
            vararg values: Pair<AggregateMetric<*>, Number>,
        ): AggregationResultGroupedByPeriod =
            AggregationResultGroupedByPeriod::class.java.constructors
                .minBy { it.parameterCount }
                .newInstance(result(*values), start, start.plusDays(1), false) as AggregationResultGroupedByPeriod

        private val AggregateMetric<*>.key get() =
            AggregateMetric::class.java
                .getMethod(
                    "getMetricKey",
                ).invoke(this) as String
    }
}
