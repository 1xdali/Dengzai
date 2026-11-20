import Foundation

/// 灯仔原创的中英双语答案库，只随「答案之书」插件分发，不编译进主 App。
/// 条数与版式参照常见「答案之书」：704 页、每个跨页右侧一条答案。文案为本项目原创，不摘录任何出版物。
/// 修改时保持每行「中文|English」，新内容追加在末尾，不要改动已有行的顺序。
enum AnswerBookLibrary {
    static let pageCount = AnswerBookPluginReply.pageCount
    static let firstAnswerPage = 9

    static let answers: [BookAnswer] = source.split(separator: "\n").enumerated().map { index, line in
        let parts = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        return BookAnswer(id: String(format: "lamp-%03d", index + 1), page: firstAnswerPage + index * 2,
                          text: parts[0], english: parts.count > 1 ? parts[1] : "")
    }

    private static let source = """
是的。|Yes.
不。|No.
毫无疑问。|Without a doubt.
现在还不是时候。|Not yet.
去做吧。|Go ahead.
再等一等。|Wait a little longer.
答案就在你已经知道的地方。|You already know the answer.
相信第一感觉。|Trust your first instinct.
别急着下结论。|Don't rush to a conclusion.
值得一试。|It's worth a try.
放手吧。|Let it go.
坚持下去。|Hold on.
换个角度看看。|Look at it from another angle.
会比你想的顺利。|It will go better than you think.
先照顾好自己。|Take care of yourself first.
问问你信任的人。|Ask someone you trust.
时机会告诉你。|Timing will tell.
这件事急不得。|This can't be rushed.
勇敢一点。|Be a little braver.
保持耐心。|Be patient.
答案是肯定的。|The answer is yes.
最好不要。|Better not.
你值得更好的。|You deserve better.
把它写下来。|Write it down.
睡一觉再决定。|Sleep on it.
今天就开始。|Start today.
不必在意别人的看法。|Don't mind what others think.
这是一个好兆头。|It's a good sign.
留心细节。|Mind the details.
顺其自然。|Let it be.
不要回头。|Don't look back.
回头看看来时的路。|Look back at how far you've come.
一切都会好起来。|It will all work out.
你需要更多信息。|You need more information.
说出来。|Say it.
保持沉默。|Stay silent.
别让恐惧替你做决定。|Don't let fear decide for you.
机会就在眼前。|The chance is right in front of you.
它不如看起来那么重要。|It matters less than it seems.
它比你以为的更重要。|It matters more than you think.
这一次，听从内心。|This time, follow your heart.
这一次，听从理智。|This time, follow your head.
不妨大胆一些。|Dare a little more.
小心行事。|Proceed with care.
你并不孤单。|You are not alone.
先把眼前的事做好。|Finish what's in front of you first.
答案会在路上出现。|The answer will appear along the way.
不要强求。|Don't force it.
主动一点。|Make the first move.
退一步海阔天空。|Step back and the sky opens up.
这是值得的。|It's worth it.
代价可能太高。|The price may be too high.
你会感谢现在的自己。|You'll thank yourself for this.
别把它想得太复杂。|Don't overthink it.
需要再考虑一下。|Think it over once more.
相信过程。|Trust the process.
这不是你的责任。|This is not yours to carry.
你有能力处理好。|You can handle this.
放慢脚步。|Slow down.
加快行动。|Move faster.
答案藏在问题里。|The answer hides inside the question.
等待会带来更好的结果。|Waiting will bring a better result.
现在就是最好的时候。|Now is the best time.
可以，但要有计划。|Yes, but have a plan.
不可以，至少现在不行。|No, at least not now.
让它成为一次冒险。|Make it an adventure.
保持好奇心。|Stay curious.
你会找到出路。|You will find a way out.
有人在默默支持你。|Someone is quietly on your side.
不要轻易许诺。|Don't promise too easily.
信守你的承诺。|Keep your word.
这是一段必经之路。|This is a road you have to walk.
你会学到重要的东西。|You will learn something important.
答案取决于你自己。|It depends on you.
结果会出乎意料。|The outcome will surprise you.
随遇而安。|Be at ease wherever you are.
做你真正想做的事。|Do what you truly want.
做该做的事。|Do what needs to be done.
别再拖延了。|Stop putting it off.
有些事不必知道答案。|Some things don't need an answer.
现在放弃还太早。|It's too early to give up.
是时候放下了。|It's time to let go.
保持简单。|Keep it simple.
多给一点时间。|Give it more time.
你忽略了一个人。|You've overlooked someone.
你忽略了一件小事。|You've overlooked a small thing.
跟着感觉走。|Go with the feeling.
先听听别人怎么说。|Hear others out first.
别听别人怎么说。|Don't listen to the noise.
值得等待。|Worth the wait.
不值得等待。|Not worth the wait.
会有好消息。|Good news is coming.
做好两手准备。|Prepare for both outcomes.
问题会自己解决。|It will resolve itself.
你需要亲自去处理。|You'll need to handle it yourself.
答案很快揭晓。|You'll know soon.
你得先迈出第一步。|You have to take the first step.
就是现在。|Right now.
明天再说。|Tomorrow.
重新开始也没关系。|It's fine to start over.
保留余地。|Leave yourself room.
全力以赴。|Give it everything.
别把鸡蛋放在一个篮子里。|Don't put all your eggs in one basket.
你比你想象的更坚强。|You're stronger than you think.
不必证明给谁看。|You have nothing to prove.
这会让你成长。|This will help you grow.
是你想多了。|You're overthinking it.
你的直觉是对的。|Your intuition is right.
再确认一次。|Double-check.
不要相信表面。|Don't trust appearances.
真诚是最好的办法。|Honesty is the best way.
它会带来改变。|It will bring change.
一切都在变好。|Things are getting better.
别为了别人委屈自己。|Don't shrink yourself for others.
试着妥协。|Try to compromise.
不要妥协。|Don't compromise.
先休息一下。|Rest first.
答案比你想的简单。|The answer is simpler than you think.
你需要一个计划。|You need a plan.
没有计划也无妨。|No plan is fine too.
享受当下。|Enjoy the moment.
为未来打算。|Plan for the future.
这不是一个好主意。|Not a good idea.
这是个好主意。|It's a good idea.
别让机会溜走。|Don't let the chance slip away.
还会有下一次机会。|There will be another chance.
你会如愿以偿。|You'll get what you hope for.
可能和你期待的不同。|It may differ from what you expect.
少即是多。|Less is more.
多尝试几次。|Try a few more times.
换一种方式。|Try another way.
坚持原来的方式。|Stick with the original way.
保持开放的心态。|Keep an open mind.
划清界限。|Draw a clear line.
别把话说得太满。|Don't say too much too soon.
说清楚你的需要。|Say clearly what you need.
别害怕犯错。|Don't be afraid of mistakes.
吸取上一次的教训。|Learn from last time.
你会在意外的地方找到答案。|You'll find the answer somewhere unexpected.
答案在你身边的人那里。|The answer is with someone near you.
一个人去面对。|Face it on your own.
找人一起分担。|Share the weight with someone.
放下面子。|Set your pride aside.
保护好你的骄傲。|Guard your dignity.
答案是：会的。|It will.
答案是：不会。|It won't.
未必。|Not necessarily.
很有可能。|Very likely.
不太可能。|Unlikely.
十拿九稳。|Almost certain.
难说。|Hard to say.
再问一次，带着更清晰的问题。|Ask again with a clearer question.
保持乐观。|Stay hopeful.
做好最坏的打算。|Prepare for the worst.
怀着最好的期待。|Hope for the best.
这件事会有转机。|Things will turn around.
它会自然而然地发生。|It will happen naturally.
不要试图控制一切。|Don't try to control everything.
掌握主动权。|Take the lead.
跟随别人的脚步。|Follow someone who's been there.
走自己的路。|Walk your own path.
你已经准备好了。|You're ready.
你还需要准备。|You need more preparation.
它会让你快乐。|It will make you happy.
快乐比结果重要。|Joy matters more than the result.
别为小事烦恼。|Don't sweat the small stuff.
这件事不小，认真对待。|This isn't small. Take it seriously.
相信时间。|Trust time.
时间不等人。|Time waits for no one.
这是你的机会。|This is your chance.
这不是你的战场。|This isn't your battle.
值得争取。|Worth fighting for.
不值得争执。|Not worth the argument.
让事情冷却一下。|Let it cool down.
趁热打铁。|Strike while the iron is hot.
你需要的是勇气。|What you need is courage.
你需要的是耐心。|What you need is patience.
你需要的是休息。|What you need is rest.
你需要的是改变。|What you need is change.
别让过去拖住你。|Don't let the past hold you back.
过去的经验会帮你。|Your past will guide you.
一切皆有可能。|Anything is possible.
接受它。|Accept it.
改变它。|Change it.
离开它。|Walk away from it.
留下来。|Stay.
出发吧。|Set out.
慢慢来，会更快。|Go slowly; you'll get there sooner.
你的努力会被看见。|Your effort will be seen.
不要只看结果。|Don't look only at the outcome.
答案会令你安心。|The answer will put you at ease.
答案会让你惊讶。|The answer will surprise you.
别对自己太苛刻。|Don't be so hard on yourself.
对自己诚实。|Be honest with yourself.
你已经做得很好了。|You're already doing well.
还能做得更好。|You can do better.
问题不在你。|The problem isn't you.
从自身找原因。|Look within for the cause.
不要害怕拒绝。|Don't be afraid to say no.
试着答应下来。|Try saying yes.
世事难料。|Life is unpredictable.
一切早有安排。|It's all in its place.
做出选择，然后不再回头。|Choose, then don't look back.
留一条退路。|Keep a way back.
保持专注。|Stay focused.
分散一下注意力。|Take your mind off it.
这件事值得你的时间。|This deserves your time.
别在这上面浪费时间。|Don't waste your time on this.
你会因此松一口气。|You'll breathe easier for it.
你可能会后悔。|You may regret it.
你不会后悔。|You won't regret it.
倾听你的身体。|Listen to your body.
相信你的经验。|Trust your experience.
不要被情绪左右。|Don't let emotions steer.
允许自己难过一会儿。|Allow yourself to be sad for a while.
笑一笑。|Smile.
答案在明天的阳光里。|The answer comes with tomorrow's light.
是时候改变了。|It's time for a change.
维持现状。|Keep things as they are.
大胆提出你的要求。|Ask boldly for what you want.
先付出，再期待回报。|Give first, then expect.
不求回报地去做。|Do it without expecting anything back.
一定会有收获。|There will be something gained.
注意你的言辞。|Watch your words.
行动胜于言语。|Actions speak louder.
答案就在今晚。|You'll know tonight.
等到下一个季节。|Wait for the next season.
会有人帮你。|Someone will help you.
你会帮到别人。|You will help someone.
善良会有回报。|Kindness will come back to you.
别人的意见只供参考。|Others' opinions are just for reference.
这需要团队合作。|This needs teamwork.
你一个人就够了。|You alone are enough.
相信你所爱的人。|Trust those you love.
保持距离。|Keep your distance.
靠近一点。|Come closer.
给彼此空间。|Give each other space.
主动联系。|Reach out.
等对方先开口。|Let them speak first.
原谅，但别忘记。|Forgive, but remember.
原谅吧。|Forgive.
你会找到平衡。|You will find balance.
不要贪心。|Don't be greedy.
你可以拥有更多。|You can have more.
把握分寸。|Know your limits.
超越你的极限。|Go beyond your limits.
这是一个转折点。|This is a turning point.
一切才刚刚开始。|It's only the beginning.
是时候画上句号了。|It's time to close the chapter.
答案并不唯一。|There's more than one answer.
两个选择都不错。|Both choices are good.
两个选择都不对。|Neither choice is right.
还有第三种选择。|There's a third option.
不要只看眼前。|Look beyond the moment.
看清眼前。|See what's right in front of you.
现实一点。|Be realistic.
做做梦也无妨。|Dreaming is allowed.
别太在意得失。|Don't fixate on gain or loss.
仔细算一算。|Do the math.
钱不是问题。|Money isn't the issue.
注意开销。|Watch your spending.
健康第一。|Health first.
这会是美好的回忆。|It will be a good memory.
它会成为一个故事。|It will become a story.
不要辜负自己。|Don't let yourself down.
有些人不值得。|Some people aren't worth it.
这个人值得。|This person is worth it.
你会遇到对的人。|You'll meet the right person.
答案会通过别人告诉你。|Someone else will tell you the answer.
留意身边的信号。|Watch for the signs around you.
保持谦逊。|Stay humble.
自信一点。|Be more confident.
别逞强。|Don't push past what's wise.
你可以求助。|It's okay to ask for help.
你已经拥有所需的一切。|You already have all you need.
缺的只是一点运气。|All you lack is a little luck.
运气站在你这边。|Luck is on your side.
靠自己，不靠运气。|Rely on yourself, not luck.
这次不会太难。|It won't be too hard this time.
会有一些波折。|There will be some bumps.
挺过去就好了。|Just get through it.
换个环境会好些。|A change of scene will help.
回到起点看看。|Go back to where it started.
你会得到想要的答案。|You'll get the answer you want.
你会得到需要的答案。|You'll get the answer you need.
忘掉它一段时间。|Forget about it for a while.
记住这一刻。|Remember this moment.
答案会在梦里出现。|The answer may come in a dream.
去一个安静的地方想想。|Think it over somewhere quiet.
去人多的地方走走。|Go somewhere lively.
答案在路上。|The answer is on its way.
不必解释。|No need to explain.
把话说开。|Talk it through.
做出让步。|Give a little ground.
寸步不让。|Hold your ground.
相信自己的判断。|Trust your judgment.
征求专业意见。|Get expert advice.
这是一个学习的机会。|It's a chance to learn.
你会做出正确的决定。|You'll make the right decision.
没有错误的选择。|There's no wrong choice here.
别回头看。|Don't look over your shoulder.
答案还在变化。|The answer is still changing.
这一切都有意义。|All of this means something.
别想太远。|Don't think too far ahead.
走一步看一步。|Take it one step at a time.
看得远一点。|Look further ahead.
珍惜你拥有的。|Cherish what you have.
放下你不需要的。|Let go of what you don't need.
答案是爱。|The answer is love.
答案是时间。|The answer is time.
答案是勇气。|The answer is courage.
答案是坚持。|The answer is persistence.
答案是改变。|The answer is change.
答案是放下。|The answer is letting go.
不要被困在原地。|Don't stay stuck.
停下来也是一种前进。|Pausing is also a way forward.
很快就会过去。|It will pass soon.
这将持续一段时间。|This will last a while.
值得庆祝。|Worth celebrating.
低调一些。|Keep it low-key.
宣告给全世界。|Tell the world.
先不要告诉别人。|Keep it to yourself for now.
你会被理解。|You will be understood.
不必所有人都理解。|Not everyone needs to understand.
信任需要时间。|Trust takes time.
给对方一次机会。|Give them a chance.
给自己一次机会。|Give yourself a chance.
这是命运的安排。|This was meant to be.
命运掌握在你手中。|Your fate is in your hands.
一切都会水到渠成。|It will all fall into place.
别错过这一次。|Don't miss this one.
错过了也没关系。|It's okay to miss it.
你心里已有答案。|You already have the answer in your heart.
答案藏在你的犹豫里。|The answer is hidden in your hesitation.
别让完美成为借口。|Don't let perfect be an excuse.
足够好就是好。|Good enough is good.
再坚持一下就到了。|Hold on a bit more; you're almost there.
换一条路走。|Take another road.
此路不通。|This road is closed.
前方一片光明。|The way ahead is bright.
先看清楚再说。|Look before you leap.
跳下去吧。|Take the leap.
它会如你所愿。|It will be as you wish.
它会以另一种方式实现。|It will happen another way.
留一盏灯给自己。|Leave a light on for yourself.
比起答案，先问对问题。|Ask the right question before seeking the answer.
风会转向。|The wind will turn.
合上书，去做吧。|Close the book and go do it.
"""
}
