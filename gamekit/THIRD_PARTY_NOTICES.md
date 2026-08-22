# GameKit 第三方声明

GameKit `1.0.0` 在参考项目的 `game.project` 中声明以下锁定 release 的 Defold Library 依赖。它们由 Defold/Bob 下载，**不会复制进 GameKit release ZIP**。Defold 不会从 GameKit 递归解析这些 URL：消费者为已实测 core 声明 Lang、Orthographic、Tweener；只有使用可选 Druid adapter 时才增加 Event、Druid。构建或再分发应用的消费者必须检查并保留精确依赖 archive 提供的许可证材料。

| 依赖 | 锁定 archive | 项目许可证 |
|---|---|---|
| Defold Lang 5 | <https://github.com/Insality/defold-lang/archive/refs/tags/5.zip> | MIT |
| Defold Event 21 | <https://github.com/Insality/defold-event/archive/refs/tags/21.zip> | MIT |
| Druid 1.2.6 | <https://github.com/Insality/druid/archive/refs/tags/1.2.6.zip> | MIT |
| Orthographic 3.6.3 | <https://github.com/britzl/defold-orthographic/archive/refs/tags/3.6.3.zip> | MIT |
| Defold Tweener 6 | <https://github.com/Insality/defold-tweener/archive/refs/tags/6.zip> | MIT；包含采用下述 BSD 条款的 Robert Penner easing equation |

如果本摘要与上游 archive 不一致，以权威项目页面及其许可证文件为准。Defold Asset Portal 将 Defold Tweener 标为 MIT；下载的 tag-6 `tweener.lua` 还为改编的 easing equation 内嵌以下声明。

## Robert Penner Easing Equation：中文理解说明

以下中文仅帮助理解，不替代后面的英文法律原文：

- Copyright © 2001 Robert Penner，保留所有权利。
- 允许以源代码或二进制形式重新分发和使用，也允许修改，但必须满足列出的保留声明条件。
- 源码分发必须保留版权声明、条件列表和免责声明。
- 二进制分发必须在文档或其他材料中重现版权声明、条件列表和免责声明。
- 未经书面许可，不得使用作者或贡献者姓名为派生产品背书或推广。
- 软件按“原样”提供，不附带明示或默示担保；权利人和贡献者不承担条款所列损失责任。

## Robert Penner Easing Equation：必须保留的英文原文

Copyright © 2001 Robert Penner  
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

- Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
- Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.
- Neither the name of the author nor the names of contributors may be used to endorse or promote products derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

## GameKit 自身许可证

GameKit 由仓库所有者以 MIT License 发布，完整正文位于根 `LICENSE.md`，并由确定性打包器强制收录进每个 release ZIP。MIT 许可允许使用、复制、修改、合并、发布、分发、再许可和销售，但分发的软件或其实质部分必须保留版权声明与许可声明；软件按“原样”提供，不附带担保。GameKit 的 MIT 许可不替代上述第三方依赖各自的许可证义务。本文件是工程清单，不是法律意见。
