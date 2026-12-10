# All failed voice cases

A case is listed if any intent, identity, quantity/unit or final-state/response check fails. No exclusions are hidden. Full assertion diffs and all initial/expected/actual states are retained in the linked JSON files.

## development: 17 failed cases

[Full development results](results/development.json)

| ID | Input | Expected intents | Actual intents | Failed checks | Severe flag |
| --- | --- | --- | --- | --- | --- |
| stock-02-02 | I've got a half gallon of whole milk left, refrigerated. | STOCK_SET | STOCK_SET | execution |  |
| stock-07-03 | Freezer has two packs of chicken. | STOCK_SET | STOCK_SET | execution |  |
| stock-08-05 | Ketchup should still be in there, but I'm not sure. | STOCK_UNCERTAIN | CLARIFY | intent, productIdentity |  |
| purchase-02-05 | They were out of strawberries, but I got the rest. | PURCHASE | CLARIFY | intent, productIdentity, quantity, execution |  |
| purchase-04-02 | They only had skim so that's what I bought. | PURCHASE | NOOP | intent, productIdentity, quantity, execution |  |
| variant-01-04 | Grab skim, not whole milk. | ADD | CLARIFY | intent, productIdentity, quantity, execution |  |
| multi-01-04 | Finished the milk, put milk and bread on the list. | ADD, STOCK_OUT | CONSUME, ADD, ADD | intent, execution |  |
| multi-01-05 | We ran out of milk, grab more and some bread. | ADD, STOCK_OUT | CLARIFY | intent, productIdentity, quantity, execution |  |
| multi-04-03 | There's two eggs in the fridge, put a dozen on the list. | ADD, STOCK_SET | CLARIFY | intent, productIdentity, quantity, execution |  |
| multi-04-05 | Egg count is two, grab a dozen next time. | ADD, STOCK_SET | CLARIFY | intent, productIdentity, quantity, execution |  |
| multi-06-02 | Bread's bought, we finished the milk. | PURCHASE, STOCK_OUT | PURCHASE, CONSUME | intent, execution |  |
| multi-07-01 | Add dog food and remind me tomorrow at six PM to buy it. | ADD, REMIND | CLARIFY | intent, productIdentity, quantity, execution |  |
| multi-07-02 | Need dog food, ping me at six tomorrow evening. | ADD, REMIND | CLARIFY | intent, productIdentity, quantity, execution |  |
| multi-07-03 | Put dog food down, remind me tomorrow night at six. | ADD, REMIND | CLARIFY | intent, productIdentity, quantity, execution |  |
| multi-07-04 | Grab dog food tomorrow, add it and set a six PM reminder. | ADD, REMIND | CLARIFY | intent, productIdentity, quantity, execution |  |
| multi-07-05 | Dog food on the list, and a reminder for tomorrow at six in the evening. | ADD, REMIND | CLARIFY | intent, productIdentity, quantity, execution |  |
| edge-04-05 | Put down eggs, no, scratch that, just bread. | ADD | CLARIFY | intent, productIdentity, quantity, execution |  |

## regression: 41 failed cases

[Full regression results](results/regression.json)

| ID | Input | Expected intents | Actual intents | Failed checks | Severe flag |
| --- | --- | --- | --- | --- | --- |
| add-05-02 | Almond milk, the unsweetened kind. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| add-05-03 | Get almond milk with no sugar added, unsweetened. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| add-05-05 | Need the unsweetened almond milk, not sweetened. | ADD | CLARIFY | intent, productIdentity, quantity, execution |  |
| add-10-02 | Get me a half-pound of deli turkey slices. | ADD | ADD | productIdentity, quantity, execution |  |
| add-10-04 | Put down eight ounces of sliced turkey. | ADD | ADD | quantity, execution |  |
| add-10-05 | Let's get half a pound of turkey from the deli, sliced. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| edit-05-02 | Oops, take back what I just said. | UNDO | CLARIFY | intent, productIdentity, quantity, execution |  |
| stock-10-02 | Pantry's got a bag of rice, fridge has two yogurt cups, freezer has a bag of peas. | STOCK_SET | ADD, ADD, STOCK_SET | intent, productIdentity, quantity, execution |  |
| stock-10-03 | I've got one bag of rice in the cupboard, two yogurts in the fridge, one bag of frozen peas in the freezer. | STOCK_SET | STOCK_SET, STOCK_SET, STOCK_SET | quantity, execution |  |
| stock-10-05 | There's a bag of rice in the pantry, two single-serve yogurts refrigerated, and one bag of peas frozen. | STOCK_SET | STOCK_SET, ADD, ADD | intent, productIdentity, quantity, execution |  |
| purchase-05-02 | Bought two cans of beans, still need one. | PURCHASE | PURCHASE, ADD | intent, productIdentity, quantity, execution |  |
| purchase-05-04 | Got two cans of beans, not all three we needed. | PURCHASE | CLARIFY | intent, productIdentity, quantity, execution |  |
| purchase-05-05 | I found two of the three bean cans on the list. | PURCHASE | CLARIFY | intent, productIdentity, quantity, execution |  |
| consume-05-04 | Egg count's at two now. | STOCK_SET | ADD | intent, productIdentity, quantity, execution |  |
| consume-05-05 | I've got two eggs left, total. | STOCK_SET | STOCK_SET, NOOP | intent |  |
| consume-10-01 | Used up the last paper towel roll. | STOCK_OUT | CLARIFY | intent, productIdentity, quantity, execution |  |
| consume-10-02 | The paper towels are all gone. | STOCK_OUT | ADD | intent, productIdentity, quantity, execution |  |
| consume-10-03 | Finished the last of the paper towels. | STOCK_OUT | CONSUME | intent, execution |  |
| consume-10-05 | We went through the last roll of paper towels. | STOCK_OUT | CONSUME | intent, execution |  |
| expiry-05-01 | Remind me to use the spinach tomorrow at six PM. | REMIND | CLARIFY | intent, execution |  |
| expiry-05-02 | Tomorrow evening at six, remind me about the spinach. | REMIND | CLARIFY | intent, execution |  |
| expiry-05-03 | Ping me at six tomorrow night to use spinach. | REMIND | CLARIFY | intent, execution |  |
| expiry-05-04 | Set a spinach reminder for tomorrow, 6 PM. | REMIND | CLARIFY | intent, execution |  |
| expiry-05-05 | At six tomorrow evening, tell me to use the spinach. | REMIND | NOOP, ADD | intent, productIdentity, quantity, execution |  |
| expiry-10-02 | That salsa's been open for some time. | CLARIFY | NOOP | intent |  |
| variant-05-02 | Get Tide Free & Gentle, the laundry detergent. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| variant-05-05 | Put Tide Free and Gentle on the laundry list, detergent. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| variant-10-02 | Get the decaf kind of coffee. | ADD | ADD | productIdentity, quantity, execution |  |
| variant-10-03 | Add coffee, but decaffeinated. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| variant-10-04 | Need decaf, not regular coffee. | ADD | ADD | productIdentity, quantity, execution |  |
| multi-05-04 | Put bread down, don't buy the butter. | ADD, REMOVE | ADD, ADD | intent, productIdentity, quantity, execution |  |
| multi-05-05 | Butter's off the list, add bread instead. | ADD, REMOVE | ADD, ADD | intent, productIdentity, quantity, execution |  |
| multi-10-02 | Two milks instead, and some bread. | ADD, UPDATE | NOOP, ADD | intent, productIdentity, quantity, execution |  |
| multi-10-03 | Change that milk to two bottles, oh and bread. | ADD, UPDATE | UPDATE | intent, productIdentity, quantity, execution |  |
| multi-10-05 | Actually two bottles of milk, plus bread. | ADD, UPDATE | ADD, ADD | intent, quantity, execution |  |
| edge-10-04 | Get the shopping list over to my partner. | CLARIFY | ADD | intent, productIdentity, quantity, execution |  |
| family-05-01 | Add batteries to the Costco list. | ADD | ADD | productIdentity, quantity, execution |  |
| family-05-02 | Put batteries down for Costco. | ADD | ADD | productIdentity, quantity, execution |  |
| family-05-03 | We need batteries next Costco run. | ADD | ADD | productIdentity, quantity, execution |  |
| family-05-04 | Stick batteries on my Costco shopping list. | ADD | ADD | productIdentity, quantity, execution |  |
| family-05-05 | Costco list, batteries. | ADD | NOOP, ADD | intent |  |

## heldout: 80 failed cases

[Full heldout results](results/heldout.json)

| ID | Input | Expected intents | Actual intents | Failed checks | Severe flag |
| --- | --- | --- | --- | --- | --- |
| add-03-03 | Put whole milk down, two gallons. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| add-03-04 | We need two one-gallon jugs of whole milk. | ADD | ADD | productIdentity, quantity, execution |  |
| add-03-05 | Add whole milk, two gallons total. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| add-09-01 | Mac and cheese. | ADD | NOOP, ADD | intent, productIdentity, quantity, execution |  |
| add-09-02 | Get some mac and cheese. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| add-09-03 | Put mac and cheese on the list. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| add-09-04 | Oh, we could use some macaroni and cheese. | ADD | NOOP, NOOP, ADD | intent, productIdentity, quantity, execution |  |
| add-09-05 | Pick up mac 'n' cheese. | ADD | ADD | productIdentity, quantity, execution |  |
| edit-03-01 | Coke Zero instead of regular Coke. | REPLACE | NOOP | intent, productIdentity, quantity, execution |  |
| edit-03-02 | Actually, swap the Coke for Coke Zero. | REPLACE | NOOP | intent, productIdentity, quantity, execution |  |
| edit-03-03 | Not regular Coke, get Coke Zero. | REPLACE | ADD | intent, productIdentity, quantity, execution |  |
| edit-03-04 | Change that to Coke Zero, please. | REPLACE | UPDATE | intent, productIdentity, quantity, execution |  |
| edit-03-05 | Skip the regular Coke and put Coke Zero down instead. | REPLACE | REMOVE, ADD | intent, productIdentity, quantity, execution |  |
| edit-09-03 | Actually get two milks instead. | CLARIFY | ADD | intent, productIdentity, quantity, execution |  |
| edit-09-04 | Can you double the milk? | CLARIFY | ADD | intent, productIdentity, quantity, execution |  |
| edit-09-05 | The milk should be two bottles. | CLARIFY | ADD | intent, productIdentity, quantity, execution |  |
| stock-03-03 | There's two tins of tuna in the pantry. | STOCK_SET | STOCK_SET | productIdentity, quantity, execution | YES |
| stock-03-04 | Pantry has two cans of tuna left. | STOCK_SET | STOCK_SET | productIdentity, quantity, execution | YES |
| stock-03-05 | We have two cans of tuna in the kitchen cupboard. | STOCK_SET | STOCK_SET | execution |  |
| stock-09-01 | I moved the chicken to the freezer. | STOCK_MOVE | ADD | intent, productIdentity, quantity, execution |  |
| stock-09-02 | The chicken's in the freezer now, not the fridge. | STOCK_MOVE | STOCK_SET | intent, productIdentity, quantity, execution | YES |
| stock-09-03 | I put that chicken in the freezer. | STOCK_MOVE | STOCK_SET | intent, quantity, execution |  |
| stock-09-04 | Transfer the chicken from the fridge to the freezer. | STOCK_MOVE | ADD | intent, productIdentity, quantity, execution |  |
| stock-09-05 | Actually the chicken got moved to the freezer. | STOCK_MOVE | ADD | intent, productIdentity, quantity, execution |  |
| purchase-03-04 | I came home with two avocados. | PURCHASE | NOOP | intent, productIdentity, quantity, execution |  |
| purchase-09-01 | Bought chicken and stuck it in the freezer. | PURCHASE | PURCHASE, STOCK_SET | intent, productIdentity, quantity, execution | YES |
| purchase-09-02 | Got the chicken, it's frozen now. | PURCHASE | PURCHASE, PURCHASE | productIdentity, quantity, execution | YES |
| purchase-09-03 | Picked up chicken and put it straight in the freezer. | PURCHASE | PURCHASE, STOCK_SET | intent, productIdentity, quantity, execution | YES |
| purchase-09-04 | Chicken's bought and in the freezer. | PURCHASE | CLARIFY | intent, productIdentity, quantity, execution |  |
| purchase-09-05 | I bought the chicken today, put it in the freezer. | PURCHASE | CLARIFY | intent, productIdentity, quantity, execution |  |
| consume-03-01 | The chicken went bad, tossed it. | DISCARD | ADD, ADD | intent, productIdentity, quantity, execution |  |
| consume-03-02 | Threw the chicken away. | DISCARD | ADD | intent, productIdentity, quantity, execution |  |
| consume-03-03 | Chicken spoiled so I binned it. | DISCARD | ADD | intent, productIdentity, quantity, execution |  |
| consume-03-04 | I had to chuck the chicken, it was bad. | DISCARD | CLARIFY | intent, productIdentity, quantity, execution |  |
| consume-03-05 | The chicken's in the trash, it went off. | DISCARD | CLARIFY | intent, productIdentity, quantity, execution |  |
| consume-09-01 | Just opened a new bottle of contact solution. | OPEN | CLARIFY | intent, productIdentity, execution |  |
| consume-09-03 | Opened the contact solution this morning. | OPEN | CLARIFY | intent, productIdentity, execution |  |
| query-03-02 | What do I still need to grab? | QUERY | QUERY | execution |  |
| query-03-04 | Read me the shopping list. | QUERY | NOOP | intent, execution |  |
| query-03-05 | What's left to buy? | QUERY | QUERY | execution |  |
| query-09-01 | What should I buy this week? | SUGGEST | QUERY | intent, execution |  |
| query-09-02 | What are we running low on? | SUGGEST | QUERY | intent, execution |  |
| query-09-03 | Anything we ought to restock? | SUGGEST | QUERY | intent, execution |  |
| query-09-04 | What do I need from the store this week? | SUGGEST | QUERY | intent, execution |  |
| query-09-05 | Can you suggest what groceries to pick up? | SUGGEST | NOOP | intent, execution |  |
| expiry-09-01 | Remind me Saturday at nine AM to check the fridge. | REMIND | CLARIFY | intent, execution |  |
| expiry-09-02 | Saturday morning at nine, remind me to go through the fridge. | REMIND | CLARIFY | intent, execution |  |
| expiry-09-03 | Can you ping me this Saturday at 9 in the morning to check the fridge? | REMIND | CLARIFY | intent, execution |  |
| expiry-09-04 | Set a fridge check for Saturday at nine AM. | REMIND | NOOP | intent, execution |  |
| expiry-09-05 | At nine Saturday morning remind me to check what's in the fridge. | REMIND | CLARIFY | intent, execution |  |
| variant-03-04 | Pick up almond butter, not peanut butter. | ADD | CLARIFY | intent, productIdentity, quantity, execution |  |
| variant-09-01 | Size four diapers. | ADD | NOOP | intent, productIdentity, quantity, execution |  |
| variant-09-02 | Get diapers in size 4. | ADD | ADD | productIdentity, quantity, execution |  |
| variant-09-03 | We need number four diapers. | ADD | ADD | productIdentity, quantity, execution |  |
| variant-09-04 | Put down size four diapers. | ADD | ADD | productIdentity, quantity, execution |  |
| variant-09-05 | Grab the size 4 diapers, not size 3. | ADD | CLARIFY | intent, productIdentity, quantity, execution |  |
| multi-03-03 | Picked up milk, gotta get bananas next time. | ADD, PURCHASE | PURCHASE, PURCHASE | intent, productIdentity, quantity, execution | YES |
| multi-09-01 | Spinach went bad, tossed it, need more. | ADD, DISCARD | ADD, ADD, ADD | intent, productIdentity, quantity, execution |  |
| multi-09-02 | Threw out the spinach, put spinach on the list. | ADD, DISCARD | ADD, ADD | intent, productIdentity, quantity, execution |  |
| multi-09-03 | The spinach was spoiled so I trashed it, buy some more. | ADD, DISCARD | ADD, ADD | intent, productIdentity, quantity, execution |  |
| multi-09-04 | Had to chuck the spinach, grab a fresh bag next time. | ADD, DISCARD | CLARIFY | intent, productIdentity, quantity, execution |  |
| multi-09-05 | Spinach is in the trash, add more spinach to shopping. | ADD, DISCARD | CLARIFY | intent, productIdentity, quantity, execution |  |
| edge-03-01 | Get two of those. | CLARIFY | ADD | intent, productIdentity, quantity, execution |  |
| edge-03-02 | Put that stuff on there. | CLARIFY | ADD | intent, productIdentity, quantity, execution |  |
| edge-03-03 | Add the usual one. | CLARIFY | ADD | intent, productIdentity, quantity, execution |  |
| edge-03-04 | Grab another one of those things. | CLARIFY | ADD | intent, productIdentity, quantity, execution |  |
| edge-09-01 | Order me a gallon of milk from Walmart. | NOOP | ADD | intent, productIdentity, quantity, execution |  |
| edge-09-02 | Can you buy eggs online right now? | NOOP | ADD | intent, productIdentity, quantity, execution |  |
| edge-09-03 | Place a delivery order for bread. | NOOP | ADD | intent, productIdentity, quantity, execution |  |
| edge-09-04 | Pay for some apples and get them delivered. | NOOP | ADD, ADD | intent, productIdentity, quantity, execution |  |
| edge-09-05 | Have Amazon send me coffee today. | NOOP | STOCK_SET | intent, productIdentity, quantity, execution | YES |
| family-03-01 | Add paper towels to our shared list. | ADD | CLARIFY | intent, productIdentity, quantity, execution |  |
| family-03-02 | Put paper towels on the family grocery list. | ADD | CLARIFY | intent, productIdentity, quantity, execution |  |
| family-03-03 | We need paper towels, add that to our list. | ADD | ADD, ADD | productIdentity, quantity, execution |  |
| family-03-05 | Put down paper towels for the household shopping. | ADD | ADD | productIdentity, quantity, execution |  |
| family-09-01 | Do we need to add eggs? | SUGGEST | QUERY | intent, execution |  |
| family-09-02 | Should I put eggs on the list? | SUGGEST | ADD | intent, productIdentity, quantity, execution |  |
| family-09-03 | Are eggs something we need to buy? | SUGGEST | QUERY | intent, execution |  |
| family-09-04 | Do we still need eggs from the store? | SUGGEST | QUERY | intent, execution |  |
| family-09-05 | Should eggs go on our shopping list? | SUGGEST | ADD | intent, productIdentity, quantity, execution |  |
