/// 抽奖相关数据模型（对齐 web `src/api/lottery/lottery.ts`）。
class LotteryPrize {
  final int prizeID;
  final String name;
  final int quantity;
  final String wishKeyword;
  final int participantCount;
  final bool participated;

  const LotteryPrize({
    this.prizeID = 0,
    this.name = '',
    this.quantity = 0,
    this.wishKeyword = '',
    this.participantCount = 0,
    this.participated = false,
  });

  factory LotteryPrize.fromDynamic(dynamic raw) {
    if (raw is! Map) return const LotteryPrize();
    final map = raw.cast<String, dynamic>();
    int readInt(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    String readStr(String key) {
      final v = map[key];
      return v is String ? v : '';
    }

    return LotteryPrize(
      prizeID: readInt('prizeID'),
      name: readStr('name'),
      quantity: readInt('quantity'),
      wishKeyword: readStr('wishKeyword'),
      participantCount: readInt('participantCount'),
      participated: map['participated'] == true,
    );
  }
}

class LotteryWinner {
  final int userID;
  final String userName;
  final int prizeID;
  final String prizeName;

  const LotteryWinner({
    this.userID = 0,
    this.userName = '',
    this.prizeID = 0,
    this.prizeName = '',
  });

  factory LotteryWinner.fromDynamic(dynamic raw) {
    if (raw is! Map) return const LotteryWinner();
    final map = raw.cast<String, dynamic>();
    int readInt(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    String readStr(String key) {
      final v = map[key];
      return v is String ? v : '';
    }

    return LotteryWinner(
      userID: readInt('userID'),
      userName: readStr('userName'),
      prizeID: readInt('prizeID'),
      prizeName: readStr('prizeName'),
    );
  }
}

class LotteryDetail {
  final int lotteryID;
  final int postID;
  final String mode; // random | wish
  final String status; // active | drawn | closed
  final String drawAt;
  final String drawnAt;
  final int participantCount;
  final bool participated;
  final List<LotteryPrize> prizes;
  final List<LotteryWinner> winners;

  const LotteryDetail({
    this.lotteryID = 0,
    this.postID = 0,
    this.mode = 'random',
    this.status = 'active',
    this.drawAt = '',
    this.drawnAt = '',
    this.participantCount = 0,
    this.participated = false,
    this.prizes = const <LotteryPrize>[],
    this.winners = const <LotteryWinner>[],
  });

  bool get isActive => status == 'active';
  bool get isDrawn => status == 'drawn' || status == 'closed';
  bool get isWish => mode == 'wish';

  /// 许愿模式下总参与人次为各奖品参与人数之和。
  int get totalParticipants {
    if (!isWish) return participantCount;
    var sum = 0;
    for (final p in prizes) {
      sum += p.participantCount;
    }
    return sum;
  }

  /// 开奖时间（后端格式 `2006-01-02 15:04:05`）。
  DateTime? get drawAtDate => DateTime.tryParse(drawAt.replaceFirst(' ', 'T'));

  static LotteryDetail? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    if (map['isLottery'] == false) return null;
    int readInt(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    String readStr(String key) {
      final v = map[key];
      return v is String ? v : '';
    }

    final prizes = <LotteryPrize>[];
    final rawPrizes = map['prizes'];
    if (rawPrizes is List) {
      for (final p in rawPrizes) {
        prizes.add(LotteryPrize.fromDynamic(p));
      }
    }
    final winners = <LotteryWinner>[];
    final rawWinners = map['winners'];
    if (rawWinners is List) {
      for (final w in rawWinners) {
        winners.add(LotteryWinner.fromDynamic(w));
      }
    }
    final lotteryID = readInt('lotteryID');
    if (lotteryID <= 0) return null;
    return LotteryDetail(
      lotteryID: lotteryID,
      postID: readInt('postID'),
      mode: readStr('mode').isEmpty ? 'random' : readStr('mode'),
      status: readStr('status').isEmpty ? 'active' : readStr('status'),
      drawAt: readStr('drawAt'),
      drawnAt: readStr('drawnAt'),
      participantCount: readInt('participantCount'),
      participated: map['participated'] == true,
      prizes: prizes,
      winners: winners,
    );
  }
}

/// 创建抽奖帖时的奖品行输入。
class LotteryPrizeInput {
  final String name;
  final int quantity;
  final String wishKeyword;

  const LotteryPrizeInput({
    required this.name,
    required this.quantity,
    this.wishKeyword = '',
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'quantity': quantity,
        'wishKeyword': wishKeyword,
      };
}
