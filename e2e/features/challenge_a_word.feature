# @three-players = needs three players; turn order is Petros, Giannis, Kostas
# Points used here: COMP 10, COMPUTER 14, PLAN 6. COMPARY is not in the dictionary.
# Bluff bonus = 30% of the pot, rounded down, with a minimum of 2 points.

Feature: Challenge a word
  A player who thinks the last letter was a bluff can challenge whoever added it.
  The challenged player must then prove the fragment leads to a real word.

  Rule: You can challenge on your turn, once the fragment has 2 letters

    Scenario: Challenging asks the last player to prove their word
      Given a game between Petros and Giannis
      And Giannis added the last letter of "COMP"
      And it is Petros's turn
      When Petros challenges and confirms
      Then Giannis has 30 seconds to enter a word that starts with "COMP"

    Scenario: A player changes their mind before confirming
      Given a game between Petros and Giannis
      And Giannis added the last letter of "COMP"
      And it is Petros's turn
      When Petros challenges but does not confirm
      Then Giannis is not challenged
      And it is still Petros's turn

    Scenario: A single letter cannot be challenged
      Given a game between Petros and Giannis
      And Giannis added the only letter of "C"
      When it is Petros's turn
      Then Petros cannot challenge

    Scenario: A player cannot challenge out of turn
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      When it is Giannis's turn
      Then Petros cannot challenge

  Rule: The challenged player must prove their word

    Scenario: The challenged player proves the word
      Given a game between Petros and Giannis
      And Petros has challenged Giannis on "COMP"
      When Giannis answers with "COMPUTER"
      Then Giannis scores 14 points
      And Petros starts the next round

    Scenario: The answer is not a real word
      Given a game between Petros and Giannis
      And Petros has challenged Giannis on "COMP"
      When Giannis answers with "COMPARY"
      Then Petros scores the bluff bonus of 3 points
      And Giannis starts the next round

    Scenario: The fragment itself does not count as proof
      Given a game between Petros and Giannis
      And Petros has challenged Giannis on "PLAN"
      When Giannis answers with "PLAN"
      Then Petros scores the bluff bonus of 2 points
      And Giannis starts the next round

    Scenario: The challenged player runs out of time
      Given a game between Petros and Giannis
      And Petros has challenged Giannis on "COMP"
      When Giannis's 30 seconds run out
      Then Petros scores the bluff bonus of 3 points
      And Giannis starts the next round

    Scenario: An answer under 4 letters can be corrected
      Given a game between Petros and Giannis
      And Petros has challenged Giannis on "CO"
      When Giannis answers with "COW"
      Then the answer is rejected because it has fewer than 4 letters
      And Giannis can answer again in the time that is left

    Scenario: An answer that does not start with the fragment can be corrected
      Given a game between Petros and Giannis
      And Petros has challenged Giannis on "LAN"
      When Giannis answers with "PLANET"
      Then the answer is rejected because it does not start with "LAN"
      And Giannis can answer again in the time that is left

  @three-players
  Rule: With three players, the third player can join the challenge or pass

    Scenario: The third player joins and it was a bluff
      Given a game between Petros, Giannis and Kostas
      And Kostas has challenged Giannis on "COMP"
      And Petros has joined the challenge
      When Giannis answers with "COMPARY"
      Then the points scored are:
        | Petros  | 3 |
        | Giannis | 0 |
        | Kostas  | 3 |
      And Giannis starts the next round

    Scenario: The third player joins and the word was real
      Given a game between Petros, Giannis and Kostas
      And Kostas has challenged Giannis on "COMP"
      And Petros has joined the challenge
      When Giannis answers with "COMPUTER"
      Then the points scored are:
        | Petros  | 0  |
        | Giannis | 14 |
        | Kostas  | 0  |
      And Kostas starts the next round

    Scenario: The third player passes and it was a bluff
      Given a game between Petros, Giannis and Kostas
      And Kostas has challenged Giannis on "COMP"
      And Petros has passed
      When Giannis answers with "COMPARY"
      Then the points scored are:
        | Petros  | 0 |
        | Giannis | 0 |
        | Kostas  | 3 |

    Scenario: The answer comes before the third player has decided
      Given a game between Petros, Giannis and Kostas
      And Kostas has challenged Giannis on "COMP"
      And Petros has not joined or passed yet
      When Giannis answers with "COMPARY"
      Then Kostas scores the bluff bonus of 3 points
      And Petros scores nothing
      And Petros can no longer join the challenge

    Scenario: The third player cannot change their decision
      Given a game between Petros, Giannis and Kostas
      And Kostas has challenged Giannis on "COMP"
      When Petros joins the challenge
      Then Petros sees their decision
      And Petros cannot join or pass again

  Rule: A challenge can win the game

    Scenario: The challenger reaches 50 points
      Given a game between Petros and Giannis
      And Petros has 48 points
      And Petros has challenged Giannis on "COMP"
      When Giannis answers with "COMPARY"
      Then the game ends
      And Petros wins with 51 points
