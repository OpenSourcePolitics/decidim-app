# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Content
    describe CsvBundler do
      subject(:bundler) { described_class.new(organization:) }

      let(:organization) { create(:organization) }
      let(:participatory_process) { create(:participatory_process, organization:) }
      let(:component) { create(:meeting_component, participatory_space: participatory_process) }
      let!(:meeting) { create(:meeting, :published, id: 900_001, component:) }
      let!(:other_meeting) { create(:meeting, :published, component:) }
      # A meeting of another organization, in a component whose id is the id of an exported meeting
      let!(:foreign_component) { create(:meeting_component, id: meeting.id, organization: create(:organization)) }
      let!(:foreign_meeting) { create(:meeting, :published, component: foreign_component) }

      # `switch_url_port` reads the port of a running server, which a spec doesn't have: it skips that in a console.
      before { stub_const("Rails::Console", Class.new) }

      delegate :uid, to: :bundler

      def rows(resource, name)
        export = bundler.bundle.find { |item| item[:path].match?(%r{#{uid(resource)}/\d+---#{name}\z}) }
        export ? CSV.parse(export[:data], headers: true, col_sep: ",").map(&:to_h) : []
      end

      def uids(resource, name)
        rows(resource, name).map { |row| row["uid"] }
      end

      it "exports each meeting's attachments in its own folder" do
        attachment = create(:attachment, :with_pdf, attached_to: meeting)
        other_attachment = create(:attachment, :with_pdf, attached_to: other_meeting)
        create(:attachment, :with_pdf, attached_to: foreign_meeting)

        expect(uids(meeting, "attachments")).to eq([uid(attachment)])
        expect(uids(other_meeting, "attachments")).to eq([uid(other_attachment)])
      end

      it "exports each meeting's attachment collections in its own folder" do
        collection = create(:attachment_collection, collection_for: meeting)
        create(:attachment_collection, collection_for: foreign_meeting)

        expect(uids(meeting, "attachment-collections")).to eq([uid(collection)])
        expect(uids(other_meeting, "attachment-collections")).to be_empty
      end

      it "exports each meeting's followers in its own folder" do
        follow = create(:follow, followable: meeting, user: create(:user, :confirmed, organization:))
        create(:follow, followable: foreign_meeting, user: create(:user, :confirmed, organization: foreign_meeting.organization))

        expect(uids(meeting, "followers")).to eq([uid(follow)])
        expect(uids(other_meeting, "followers")).to be_empty
      end

      shared_examples "a container without its deleted and hidden comments" do
        let(:author) { create(:user, :confirmed, organization:) }
        let!(:comment) { create(:comment, commentable:, author:) }
        let!(:deleted_comment) { create(:comment, :deleted, commentable:, author:) }
        let!(:hidden_comment) { create(:comment, commentable:, author:).tap { |comment| create(:moderation, :hidden, reportable: comment) } }
        let!(:vote) { create(:comment_vote, comment:, author:) }

        before { [deleted_comment, hidden_comment].each { |comment| create(:comment_vote, comment:, author:) } }

        it "leaves out the deleted and hidden comments, and their votes" do
          expect(uids(container, "comments")).to eq([uid(comment)])
          expect(uids(container, "comment-votes")).to eq([uid(vote)])
        end
      end

      context "with comments on a meeting" do
        let(:commentable) { meeting }
        let(:container) { meeting }

        it_behaves_like "a container without its deleted and hidden comments"
      end

      context "with comments on a budget's project" do
        let(:budget) { create(:budget, component: create(:budgets_component, participatory_space: participatory_process)) }
        let(:commentable) { create(:project, budget:) }
        let(:container) { budget }

        it_behaves_like "a container without its deleted and hidden comments"
      end
    end
  end
end
