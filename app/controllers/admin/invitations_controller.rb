module Admin
  # Invitations to make an account here (to run games of your own).
  class InvitationsController < BaseController
    include HearthAuth::SendsInvitations

    def index
      @invitations = Invitation.includes(:invited_by).order(created_at: :desc)
    end

    def new
      @invitation = Invitation.new
    end

    def create
      @invitation = Invitation.new(invitation_params.merge(invited_by: current_user))
      if issue_invitation(@invitation)
        redirect_to admin_invitation_path(@invitation)
      else
        render :new, status: :unprocessable_content
      end
    end

    def show
      @invitation = Invitation.find(params[:id])
      @join_url = flash[:invite_link]
    end

    def resend
      invitation = Invitation.find(params[:id])
      if invitation.pending?
        reissue_invitation(invitation)
        redirect_to admin_invitation_path(invitation)
      else
        redirect_to admin_invitations_path, alert: "That invitation can no longer be used."
      end
    end

    def destroy
      Invitation.find(params[:id]).destroy
      redirect_to admin_invitations_path, notice: "Invitation cancelled.", status: :see_other
    end

    private

    def invitation_params
      params.require(:invitation).permit(:email, :note)
    end
  end
end
