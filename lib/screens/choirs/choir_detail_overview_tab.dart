// ignore_for_file: invalid_use_of_protected_member
part of 'choir_detail_screen.dart';

/// The overview tab: the choir's details, its figures and its recent activity.
extension _ChoirDetailOverview on _ChoirDetailScreenState {
  Widget _buildOverviewTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildQuickActions(),
          _buildNextEventCard(),
          _buildChoirInfoCard(),
          const SizedBox(height: 16),
          _buildStatisticsCard(),
          const SizedBox(height: 16),
          _buildRecentActivityCard(),
        ],
      ),
    );
  }

  /// The two things a leader does most, without changing tab.
  Widget _buildQuickActions() {
    final canTake = _allowed(ChoirPermission.takeAttendance);
    if (!canTake && !_canManageMembers) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (canTake)
            ElevatedButton.icon(
              onPressed: () => _takeAttendance(),
              icon: const Icon(Icons.check_circle, size: 16),
              label: Text(context.tr('takeAttendance')),
              style: ElevatedButton.styleFrom(
                backgroundColor: MusicLibraryColors.primary,
                foregroundColor: Colors.white,
              ),
            ),
          if (_canManageMembers)
            OutlinedButton.icon(
              onPressed: _showAddMemberDialog,
              icon: const Icon(Icons.person_add, size: 16),
              label: Text(context.tr('choirAddMemberTitle')),
            ),
        ],
      ),
    );
  }

  Widget _buildNextEventCard() {
    final event = _nextEvent;
    final at = event?.startsAt;
    final time = at == null
        ? ''
        : ' · ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MusicLibraryColors.midiAccent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: MusicLibraryColors.midiAccent.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.event, color: MusicLibraryColors.midiAccent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('choirNextEventLabel'),
                  style: mlText(
                    size: 11,
                    color: MusicLibraryColors.textSecondary,
                  ),
                ),
                Text(
                  event == null
                      ? context.tr('choirNoUpcomingEvent')
                      : event.title,
                  style: mlText(size: 15, weight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (at != null)
                  Text(
                    '${_formatDate(at)}$time',
                    style: mlText(
                      size: 12,
                      color: MusicLibraryColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChoirInfoCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: MusicLibraryColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: widget.choir.imageUrl != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          widget.choir.imageUrl!,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return const Icon(
                              Icons.music_note,
                              color: MusicLibraryColors.primary,
                              size: 28,
                            );
                          },
                        ),
                      )
                    : const Icon(
                        Icons.music_note,
                        color: MusicLibraryColors.primary,
                        size: 28,
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.choir.name,
                      style: mlText(size: 18, weight: FontWeight.w700),
                    ),
                    if (widget.choir.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        widget.choir.description,
                        style: mlText(
                          size: 13,
                          color: MusicLibraryColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(color: MusicLibraryColors.border),
          const SizedBox(height: 16),
          _buildInfoRow(
            context.tr('choirCreatedLabel'),
            _formatDate(widget.choir.createdAt),
          ),
          const SizedBox(height: 8),
          _buildInfoRow(
            context.tr('status'),
            widget.choir.isActive
                ? context.tr('active')
                : context.tr('inactive'),
          ),
          const SizedBox(height: 8),
          _buildInfoRow(
            context.tr('choirCodeLabel'),
            _getCurrentChoir().code ?? context.tr('chNoCodeYet'),
          ),
          const SizedBox(height: 8),
          _buildInfoRow(context.tr('members'), _memberTotal().toString()),
          if (widget.choir.location != null) ...[
            const SizedBox(height: 8),
            _buildInfoRow(
              context.tr('choirLocationLabel'),
              widget.choir.location!,
            ),
          ],
          if (widget.choir.schedule != null) ...[
            const SizedBox(height: 8),
            _buildInfoRow(
              context.tr('choirScheduleLabel'),
              widget.choir.schedule!,
            ),
          ],
          // Location section
          if (_getCurrentChoir().country != null &&
                  _getCurrentChoir().country!.isNotEmpty ||
              _getCurrentChoir().diocese != null &&
                  _getCurrentChoir().diocese!.isNotEmpty ||
              _getCurrentChoir().parish != null &&
                  _getCurrentChoir().parish!.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(color: MusicLibraryColors.border),
            const SizedBox(height: 16),
            Text(
              context.tr('choirLocationLabel'),
              style: mlText(size: 15, weight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
          ],
          if (_getCurrentChoir().country != null &&
              _getCurrentChoir().country!.isNotEmpty) ...[
            _buildLocationRow(
              context.tr('choirCountryLabel'),
              _getCurrentChoir().country!,
              _getCountryFlag(_getCurrentChoir().country!),
            ),
            const SizedBox(height: 8),
          ],
          if (_getCurrentChoir().diocese != null &&
              _getCurrentChoir().diocese!.isNotEmpty) ...[
            _buildLocationRow(
              context.tr('choirDioceseLabel'),
              _getCurrentChoir().diocese!,
              '⛪',
            ),
            const SizedBox(height: 8),
          ],
          if (_getCurrentChoir().parish != null &&
              _getCurrentChoir().parish!.isNotEmpty) ...[
            _buildLocationRow(
              context.tr('choirParishLabel'),
              _getCurrentChoir().parish!,
              '🏛️',
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  /// The number of members: from the loaded list when there is one, so it
  /// agrees with the "active" figure beside it.
  int _memberTotal() {
    final loaded = Provider.of<ChoirController>(context).choirMembers.length;
    return loaded > 0 ? loaded : _getCurrentChoir().memberCount;
  }

  Widget _buildStatisticsCard() {
    final activeMembers = Provider.of<ChoirController>(
      context,
    ).choirMembers.where((m) => m.isActive).length;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('choirStatisticsLabel'),
            style: mlText(size: 15, weight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildStatisticItem(
                  title: context.tr('choirTotalMembersLabel'),
                  value: _memberTotal().toString(),
                  icon: Icons.people,
                  color: MusicLibraryColors.primary,
                ),
              ),
              Expanded(
                child: _buildStatisticItem(
                  title: context.tr('active'),
                  value: '$activeMembers',
                  icon: Icons.check_circle,
                  color: MusicLibraryColors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildStatisticItem(
                  title: context.tr('choirAttendanceRateLabel'),
                  value: _attendanceRate < 0
                      ? context.tr('choirNoDataLabel')
                      : '${_attendanceRate.round()}%',
                  icon: Icons.trending_up,
                  color: MusicLibraryColors.warning,
                ),
              ),
              Expanded(
                child: _buildStatisticItem(
                  title: context.tr('choirEventsLabel'),
                  value: '$_eventCount',
                  icon: Icons.event,
                  color: MusicLibraryColors.midiAccent,
                ),
              ),
            ],
          ),
          if (_lastSession != null) ...[
            const Divider(height: 28, color: MusicLibraryColors.border),
            _buildInfoRow(
              context.tr('choirLastSessionLabel'),
              _formatDate(_lastSession!),
            ),
            if (_neverAttended != null) ...[
              const SizedBox(height: 8),
              _buildInfoRow(
                context.tr('choirNeverAttendedLabel'),
                '$_neverAttended',
              ),
            ],
            if (_attendanceTrend != null) ...[
              const SizedBox(height: 8),
              _buildInfoRow(
                context.tr('choirTrendLabel'),
                '${_attendanceTrend! > 0.5
                    ? '▲'
                    : _attendanceTrend! < -0.5
                    ? '▼'
                    : '•'} '
                '${_attendanceTrend!.abs().round()}%',
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildStatisticItem({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(right: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 8),
          Text(
            value,
            style: mlText(size: 18, weight: FontWeight.w700, color: color),
          ),
          Text(
            title,
            style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentActivityCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                context.tr('recentActivity'),
                style: mlText(size: 15, weight: FontWeight.w700),
              ),
              const Spacer(),
              TextButton(
                onPressed: () {
                  _showAllActivitiesDialog();
                },
                child: Text(context.tr('choirViewAllAction')),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_recentActivities.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                context.tr('noRecentActivity'),
                style: mlText(
                  size: 13,
                  color: MusicLibraryColors.textSecondary,
                ),
              ),
            )
          else
            ..._recentActivities.map(
              (activity) => _buildActivityItem(
                icon: activity.icon,
                title: _activityTitle(activity),
                subtitle: activity.description,
                time: activity.timeAgo,
              ),
            ),
        ],
      ),
    );
  }

  /// The real feed carries a translation key as the heading.
  String _activityTitle(ActivityModel a) =>
      a.title.startsWith('dashAct_') ? context.tr(a.title) : a.title;

  Widget _buildActivityItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required String time,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: MusicLibraryColors.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 16, color: MusicLibraryColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: mlText(size: 14, weight: FontWeight.w600)),
                Text(
                  subtitle,
                  style: mlText(
                    size: 12,
                    color: MusicLibraryColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            time,
            style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: mlText(size: 13, color: MusicLibraryColors.textSecondary),
        ),
        Text(value, style: mlText(size: 13, weight: FontWeight.w600)),
      ],
    );
  }

  Widget _buildLocationRow(String label, String value, String icon) {
    return Row(
      children: [
        Text(icon, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 8),
        Text(
          label,
          style: mlText(size: 13, color: MusicLibraryColors.textSecondary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: mlText(size: 13, weight: FontWeight.w600),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }

  String _getCountryFlag(String country) {
    // Map common country names to flag emojis
    const countryFlags = {
      'Tanzania': '🇹🇿',
      'Kenya': '🇰🇪',
      'Uganda': '🇺🇬',
      'Rwanda': '🇷🇼',
      'Burundi': '🇧🇮',
      'Ethiopia': '🇪🇹',
      'Ghana': '🇬🇭',
      'Nigeria': '🇳🇬',
      'South Africa': '🇿🇦',
      'United States': '🇺🇸',
      'United Kingdom': '🇬🇧',
      'Canada': '🇨🇦',
      'Australia': '🇦🇺',
      'Germany': '🇩🇪',
      'France': '🇫🇷',
      'Italy': '🇮🇹',
      'Spain': '🇪🇸',
      'Brazil': '🇧🇷',
      'Argentina': '🇦🇷',
      'Mexico': '🇲🇽',
      'India': '🇮🇳',
      'China': '🇨🇳',
      'Japan': '🇯🇵',
      'Philippines': '🇵🇭',
    };

    return countryFlags[country] ??
        '🌍'; // Default globe emoji if country not found
  }

  void _showAllActivitiesDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: MusicLibraryColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Container(
            width: MediaQuery.of(context).size.width * 0.8,
            height: MediaQuery.of(context).size.height * 0.7,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      context.tr('choirAllActivitiesTitle'),
                      style: mlText(size: 18, weight: FontWeight.w700),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close,
                        color: MusicLibraryColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const Divider(color: MusicLibraryColors.border),
                const SizedBox(height: 16),
                Expanded(
                  child: FutureBuilder<List<ActivityModel>>(
                    future: DashboardService().recentActivities(
                      widget.choir.id,
                      limit: 40,
                    ),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(
                          child: CircularProgressIndicator(
                            color: MusicLibraryColors.primary,
                          ),
                        );
                      }

                      if (snapshot.hasError) {
                        return Center(
                          child: Text(
                            context.tr('choirActivitiesLoadFailed'),
                            style: mlText(
                              size: 13,
                              color: MusicLibraryColors.textSecondary,
                            ),
                          ),
                        );
                      }

                      final activities = snapshot.data ?? [];

                      if (activities.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.history,
                                size: 56,
                                color: MusicLibraryColors.textSecondary,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                context.tr('choirNoActivitiesFound'),
                                style: mlText(
                                  size: 15,
                                  color: MusicLibraryColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return ListView.builder(
                        itemCount: activities.length,
                        itemBuilder: (context, index) {
                          final activity = activities[index];
                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            decoration: BoxDecoration(
                              color: MusicLibraryColors.card,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: MusicLibraryColors.border,
                              ),
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: ListTile(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                leading: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: MusicLibraryColors.primary
                                        .withValues(alpha: 0.08),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    activity.icon,
                                    color: MusicLibraryColors.primary,
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  _activityTitle(activity),
                                  style: mlText(
                                    size: 14,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      activity.description,
                                      style: mlText(
                                        size: 12,
                                        color: MusicLibraryColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      activity.timeAgo,
                                      style: mlText(
                                        size: 11,
                                        color: MusicLibraryColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                                isThreeLine: true,
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
