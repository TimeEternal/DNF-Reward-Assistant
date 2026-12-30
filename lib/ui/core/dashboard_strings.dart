/// 领奖首页文案。活动名称、分类值与匹配规则由数据层提供。
abstract final class DashboardStrings {
  static const deleteActivity = '删除活动';
  static const cancel = '取消';
  static const delete = '删除';
  static const addActivity = '添加新活动';
  static const openCollector = '打开内置浏览器采集活动';
  static const collectorDescription = '自动抓取 DNF 官网 / 心悦 / 嘉年华接口生成步骤';
  static const createActivity = '手动新建自定义活动';
  static const editorDescription = '自定义 AMS / IDE / 心悦 / 编年执行步骤';
  static const report = '今日战报';
  static const claiming = '正在领取中...';
  static const authExpired = '登录态失效 · 需刷新';
  static const claimed = '今日已领完';
  static const disabled = '已停用 · 点圆钮开启';
  static const chronicle = '编年 4.0 全自动';
  static const helperTask = '助手任务 · 抽奖兑换';
  static const selectRole = '待选角色';
  static const noRole = '未绑定角色';
  static const scenarios = '快捷场景';
  static const allActivities = '全部活动';
  static const tileHint = '点卡片看详情 · 点圆钮单跑';
  static const emptyCategory = '当前分类下暂无活动';
  static const emptyHint = '可以使用内置采集器抓取新官网活动，或手动创建步骤';
  static const collect = '去采集新活动';
  static const busy = '任务进行中';

  static String confirmDelete(String title) => '确定删除「$title」吗？此操作不可撤销。';
  static String enable(String title) => '启用$title';
  static String run(String title) => '执行$title';
  static String running(String? title) => '正在执行 $title';
  static String accountRunning(String? name) => '$name 正在领取';
  static String completed(int steps) => '已完成 · 成功 $steps 步';
  static String errors(int steps) => '$steps 步执行异常';
  static String pending(int steps) => '$steps 个步骤 · 待执行';
  static String rewards(String first, int count) =>
      count > 1 ? '已获 $first 等$count项' : '已获 $first';
  static String lastRun(int success, int errors, bool expired) =>
      '上次执行 · 成功 $success 步 · 异常 $errors 步${expired ? " · 登录已失效" : ""}  ›';
}
